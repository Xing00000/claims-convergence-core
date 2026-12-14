# 通用人身保險、財產保險與責任保險理賠模型 v0.0.11

PostgreSQL 16 · 201 張表 · 771 個實體欄位 · 127 個明建索引 · 22 個檢視表

[多次認定與差額給付](#history11) · [保險專業詞彙](#terms) · [通用更新鎖](#locking) · [憑據串接](#evidence) · [保險標的](#subjects) · [給付範圍](#rules) · [組織與團險](#org) · [中英表名對照](#table-index) · [關係圖](#erd) · [逐欄字典](#fields) · [正規化](#fd) · [驗收案例](#checks) · [完整 DDL](#ddl)

<a id="terms"></a>

## 保險專業詞彙與適用範圍

**圖表導覽**　[流程總覽](#overview) · [契約與給付項目](#contract-map) · [分圖索引](#erd) · [欄位字典](#fields)

**詞彙基準 0.0.9，設計版 0.0.11**　兩版共用下表。讀取時先確定保險契約約定、法域與險種，再選對應概念。「模型」表示本系統為區分業務階段所採的名稱。詞典提供概念，資料表名稱及鍵由本模型定義。中文以台灣保險實務為主要讀者，個別法域規則不寫死在通用 DDL。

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
|契約／共用|Insurance contract|保險契約|雙方權利義務。保單是契約文件，保單版本用來定位適用內容|policy_versions|T §55、模型|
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
|損失／損害填補型|Indemnity, Principle of|損害填補原則|依契約填補實際損失。定額給付另按約定金額計算|expense_caps、run_expenses|N|
|費用／共用|Deductible|自負額|由契約約定自行負擔的金額。須區分金額與不給付期間|calculation_inputs、calculation_items|N、H|
|期間／團體健康險示例|Waiting period|等待期間|W 的團體健康計畫例指具資格後至保障生效前。疾病等待期間依個別契約定義|benefit_criteria|W、模型|
|期間／長照示例|Elimination period|給付免責期間|達給付資格後至開始給付前，可能也稱 waiting period。須辨別曆日或照護服務日|benefit_criteria、calculation_inputs|W|

### 關係人、給付與回收

|領域／適用|英文詞頭|模型中文|定義、舊稱與邊界|資料定位|依據|
|---|---|---|---|---|---|
|角色／共用|Insurer|保險人|承擔契約保險責任的組織|organizations、policy_roles|T §2|
|角色／共用|Proposer|要保人|台灣法英譯採 proposer，具有保險利益並申請訂約及負交付保費義務。外部 policyholder 需核對權利義務再映射|policy_roles|T §3|
|角色／共用|Insured|被保險人|契約承保的當事人，可與要保人相同。保險標的可另為財物或責任|policy_roles、benefit_subjects|N Insured、T §§4、55|
|角色／共用|Beneficiary|受益人|依約享有請求權者。候選人須經本次權利認定|policy_roles、beneficiary_findings|N Beneficiary、T §5|
|角色／共用|Applicant、claimant|申請人、理賠請求人|送件人與主張請求權的人可不同。主張仍待審查|item_parties、review_unit_claimants|H、模型|
|角色／共用|Payee、authorized recipient|收款人、授權代領人|實際收款人與給付權利人分列，代領另附授權|payment_instructions、collection_authorities|模型|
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

以下保留 0.0.9 的改名紀錄。0.0.10 僅校訂說明及圖表，沿用 0.0.9 的完整 DDL。全庫外鍵欄位 `exposure_id` 與原主鍵同步改為 `review_unit_id`，其餘業務欄位及列舉值保留。相關觸發器、索引與版本檢查函式依新名更新。既有資料庫須同步調整應用程式、函式中的表名判斷、報表與匯入對應。第 6 節為空白 schema 建置腳本，本版沒有執行資料遷移。原先重複的 BR-22 已拆開，逐帳戶占用保留 BR-22，事實共用與逐項認定改用 BR-28。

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

- 指令行 reserved_amount 包含 interest_amount。純本金填零，純利息填全額。v_payment_parts 依原指令還原實付本金及利息，退匯按 reversed_on 恢復原組成。不同義務可合併匯款。v_allocation_balance 分開保留 principal_available 及 interest_available，禁止任何一方超付。既有稅費及抵銷按本金側淨額處理，涉及利息扣繳的商品須另行配置分攤。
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

以上金額僅示範條款差異。核定、實付、未付及遲延利息分別核對。協調規則隨目標給付的理算規則版本固定，`benefit_dependencies` 逐筆列出來源給付。`v_prior_awards` 僅納入同一保單版本、對象、共用事由參照且截至理算已知時點最新已封存的正額現金核定。跨項須由受理服務為同一事由配置相同 `occurrence_ref` 並核對事故，禁止僅按日期或證號配對。不同幣別須另行處理。

- DIFFERENCE 按來源核定本金合計扣抵，上限為本次扣前額。HIGHEST 支援一筆前項與本次擇高，超過一筆前項時停止核定。每個來源只引用一次，有扣抵才連到一筆負額 PRIOR_AWARD 行。前項較高時本次增額為零。EXCLUSIVE 與 TERMINATED 遇符合來源的正額給付須拒賠，均不產生扣抵行。
- 條款服務負責確認扣前額、終止範圍、先後次序及禁止循環設定。此處限以核定本金為基準。跨保單版本、按實付扣抵、多人共用上限與多項擇高需另訂規則。前項改判或晚到時由服務反查依賴項目並重新理算，封存紀錄仍按原時點查閱。

**版本銜接**　0.0.11 提供空白資料庫建置 DDL。舊版轉換須逐筆核實標的、適用日、採用角色及取代原因。原時間戳無法推斷病況何時加重。圖、欄位字典與相依表依業務順序編排，壽險版略過財損專章並保留圖號。DDL 優先滿足外鍵相依。

### BR-28　事實共用，認定逐項保存

- 每個審理單元 固定一個保障、給付項目、承保對象及發生單位。benefit_criteria 列出該版項目必審的判準。判準引用不可變版本，criterion_outcomes 限定可用代碼。分類、等待期間、除外及因果關係分列。不同結果均保存為資料。
- 先按 assessment_cases 建立認定標的，再寫 benefit_eligibility_assessments，再掛多份 assessment_evidence 與適用的診斷、手術、量測。determination_id 是給付要件認定鍵，assessment_id 是既有量測鍵。核定及拒賠都須逐判準、逐適用標的指定一筆本次認定，可附多筆歷史依據。claim_decisions.run_id 唯一，故可直接查核定採用的認定，不重複建相同連結。原有專項查證仍保存查證來源。
- 核定前檢查選用的審理單元、判準、事故、人員、證據收件時點。服務核對判準版本的法律適用性、必要的事實種類、身分角色是否齊備及各判準如何共同影響結果。變更商品定義須另建保障版本，既有判準清單不得補改。
- 跨案件以 policy_ref、coverage_ref、benefit_ref、承保對象及 occurrence_ref 識別契約審理單元。服務需跨批改維持穩定鍵，發生鍵涵蓋實際事件、請求權對象與契約週期。不同附約可共用事實。相同單位已有決定時，後件以 DUPLICATE 或 TRANSFERRED 分流，補件回原審理單元重審。不同代碼指向同一事實仍需來源比對。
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
- limit_bases 逐計畫、憑據及來源行分配日期和用量。服務依來源拆期並核實日期，資料庫按帳戶勾稽來源總量。兩年各認列一萬、四萬時，零與五萬的帳戶分配應失敗。PERSON 使用統一對象，額度由計畫及期間區分。同幣純實支在 expense_caps 登錄，定額及混合給付另由規則核算。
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
  P --> X["付款指示與實際撥款"]
  L --> X
  X -->|部分付款或退匯| C
  X --> Y["核對未付本金、未付利息與應收溢息"]
```

**版本範圍**　本檔涵蓋單一版本完整建庫 DDL。兩版各用獨立空白 schema，請勿在既有庫重跑。從 0.0.7 升級需先回填義務鍵、事實版本、文件判斷、期限引用、實付本息與收回分攤，再啟用新檢核。無法從舊資料判定時須人工查證。下方既有案例均須補齊本節的核定前置條件。

**業界可核對範圍**　[Oracle Health Insurance 4.24.1](https://docs.oracle.com/en/industries/insurance/health-insurance-components/claims-4.24.1/operations/claims-flow/benefits/select-benefit-specifications.html) 說明逐明細選擇適用給付規格。[HL7 FHIR R4 ClaimResponse](https://hl7.org/fhir/R4/claimresponse-definitions.html#ClaimResponse.item.adjudication) 定義明細審定類別、原因及金額。前者限該產品及版本，後者為交換規格。兩項來源均不足以證實本節跨保單版本、改判與分段計息的整套流程。評選產品時應要求供應商用同一組輸入示範標準功能、設定與客製範圍，交付歷史結果及分錄供核對。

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
4. 用 claim_calculations.basis_on 選擇規則包。run_basis_dates 可另列 COVERAGE、GROUP 日期，限額改由 limit_bases 分計畫列出。前兩者未列時沿用主要基準日，GROUP 日期必須先於資格配對。效力、資格、額度分別驗證。若同一項次跨多個保障效力區間且判斷不同，按契約分開審理，單一理算內可用多個額度歸屬日。
5. 修改條款須逐項列在 run_terms。採用集合須等於 rule_modifiers，已停效的條款不得採用。服務依條款確定排除理由及優先序。團險有資格者依單位方案查 plan_benefits，無資格者依查證結果拒賠。未具名對象無法建立審理單元時，保留申請層負向比對及查證原件。

**BR-21　查證、申覆與履行。** snapshot_id 指向當次不可變事實包，應含來源版本、採用值、日期、資格與完整清單，儲存端須能驗證內容及防覆寫。案件已存在截止日前的身分查證裁定時須明選採用版本，逐筆列入 run_identities，理算輸入須由 input_evidence 對應 run_evidence。每個 required_reviews 關卡取最後一次結論，經辦不得授權自己的理算。提交後更正另立版本，禁止覆寫過去採用的事實包。

- 核定送達或依法免通知的原件逐一連 decision_notices。資料庫驗證每次核定至少有一筆及時間順序，服務驗證所有應通知人、法定期限與免通知理由。申覆先關聯原判及 review_evidence，UPHELD 維持原判，REVISED 需有申覆後直接取代原判且已封存的新核定。履行後才可關閉。
- 逐期權利增加且扣除未收追收款後仍有差額才列新增分配。減少時先解決在途款、沖減未付，再對原實付追收。同一受益人同一義務不得用同額補付及追收抵銷。重匯沿用原義務，不另造權利。
- REVISION 限負向改判沖減，其他加減款須先有 settlement_authorizations 授權，調整鍵填授權交易鍵。部署時應僅授權獨立服務建立授權紀錄，建置 DDL 未授予角色權限。利息採起含迄不含，遇停計須拆行，計息分段及停計明細依 BR-23 保存。稅費及抵銷只能扣減。跨幣指令同交易建立 fx_confirmations，依理賠幣合計乘匯率後取指定小數位。不得在本表任意改變給付本金。
- installment_events 控制單一期款，HELD 暫停、RELEASED 恢復、CANCELLED 永久取消。取消前須已處理餘額及在途款。新預占及實付重查最新核定期間與停付狀態。若在途結果未知，暫停後續送款，先對帳。豁免以 waiver_events 登錄實際執行、暫停、恢復或撤銷。

**BR-22　逐帳戶占用。** limit_programs 定義金額、日數、次數或其他計量，僅金額有幣別。limit_scopes 區分個人、標的、事故或由契約端識別的家庭、團體及保單。每一制度依 review_unit_scopes 選定一個共享範圍，再從不重疊的帳戶期間選取。個人、標的及事故比對內部鍵，集合成員資格須另由服務核對原件。每個範圍須沿用契約端唯一識別，不能為同一共享對象另造額度。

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
  P["保險契約版本"] --> C["承保項目（主約、附約、批單）"]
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

**BR-17　契約。** 保單版本內的 coverage_ref 識別投保項次。component_kind 區分 BASE、RIDER、ENDORSEMENT。商品端以 product_version_ref 及 terms_ref 提供不可變的商品及契約約定，理賠端只保存實際投保清單。coverage_relations 限同一保單版本，ATTACHED 表依附，MODIFIES 表修改，禁止循環。coverage_benefits 的鍵是承保項目加給付項次，同一種類可重複。benefit_subjects 明列適用對象並以兩組複合外鍵防止跨保障錯配。保障從生效、停效、復效至終止均追加效力點。coverage_status 先以資料截止時間篩選，再取基準日當時最近的生效點，同日取最後登錄。未知須補查，非有效僅能拒賠。主約停效是否連動附約由承保端依條款展開各項效力，不能一律推定。修改條款適用時，服務須依當時效力及優先順序選用完整規則包。

**BR-18　受理與審理。** 同號證件可並存，claim_identities 連到案件採用的身分查證版本。request_code 可空。保單已識別但無適用項目時，在 coverage_assessments 留存負向結論、審查人及理由。保單尚未識別時留在受理端，不得虛構案件。每案先登記 claim_targets，再按契約展開候選並登錄發生清單，對可能適用的項目逐一建立審理單元。item_review_units 保留多對多，直接請求不得以 NOT_APPLICABLE 略過裁定。純篩選候選若不適用，登錄 NOT_APPLICABLE 及理由。申請補充採新原件及新評估，已採用之配對不得回填。每份申請是否已送達所有應比對的保單仍由受理端核對。

**BR-19　費用與額度。** expense_splits 保存原幣分項。run_expenses 使用契約指定的 expense_pool，不得自行分池。實支須有費用分項、符合審理範圍的就醫者、申請行及所採事故，定額不登實支耗用。v_current_expenses 列出最新有效裁定的採用行。共用池必須由承保端配置，實支正額核給必須列明認列費用。服務核對實際認列、匯率與支付條件。額度見 BR-22。

#### 理賠員查詢

v_unreviewed_benefits 列出已登錄案件對象在本保單下尚未建立審理單元的給付。v_item_decisions 每筆審理單元一列，保留尚無核定的項目，分列最新流程狀態、核定結果、人員、時間及金額。同時核對未分派申請。$1 是案件鍵，$2 是送件鍵。下列為參數化查詢範例，完整建置腳本在第 6 節。

```sql
select * from v_unassigned_items where submission_id=$2;
select * from v_unreviewed_benefits where claim_id=$1;
select * from v_item_decisions where claim_id=$1
order by coverage_ref,benefit_ref,occurrence_ref,review_unit_id;
```

#### 核定、付款與結案的交易順序

1. 先匯入完整契約、效力、規則、對象與額度配置，再受理和建立審理單元。團險核給須有有效 run_group_basis。已確認無資格可用 group_exclusions 加 run_evidence 正式拒賠。兩種依據互斥，待查時皆不核定。若根本不在承保對象清單，改記申請比對結果。
2. 每次事件認定先登記 incident_revisions，同交易補齊 revision_evidence 及 revision_causes，再交由 run_incidents 引用。採用後不得補掛。理算固定當時的規則、資料截止時間、身分查證及醫療證據。artifact_ref 為 sha256 加冒號及 64 位小寫十六進位摘要，服務須保存並驗算包含引擎、條款與進位方式的規則包。名稱、身分證號、生日或性別都不能取代主體鍵。
3. 依序登錄理算明細、人工調整、資格期間、run_limits 和 run_reviews。最後一關必須為核定人本人的 AUTHORIZED，授權政策、額度及職務分離由服務查核。第一筆授權後即停止補寫理算依據，重算另開理算。現金核定保存本版權利總額，必須等於理算合計，差異先以具理由及經辦人的調整說明。純豁免或無現金拒賠可不填金額。填零時應有合計為零的計算。
4. 同一 SERIALIZABLE 交易依序新增 claim_decisions、採信與排除證據、完整 beneficiary_findings、履行義務、增加的期款及分配、沖減或追收、額度過帳，最後插入 decision_seals。核定寫入即凍結理算，提交前須封存核定。後續證據及申覆另開 review_cases，APPEAL 連回原判。後續改判指向同一審理單元最後一版，不能回寫舊判。
5. v_decision_delta 只顯示總額差。v_right_changes 以核定及受益人比較本版與前版權利差 right_delta 和實際入帳差 booked_delta，增加建新期款，減少先用 REVISION 沖減未付本金，已支付才用 OVERPAYMENT 配對 recovery_sources。原實付未沖正、同一審理單元且不能重複追收。依 BR-24 分期勾稽，服務另外核對退還義務人、稅費及利息、在途款與匯率。v_current_expenses 列出未被取代且獲核給的理算所用費用。
6. 持續給付複查另開理算，以半開期間 [起日, 迄日) 登錄 FULL、PARTIAL 或 SUSPENDED。曾採用期間的審理單元重核時須重列完整期間。已登錄期間時新期款須以 entitlement_on 落於可付期間。復工比例、所得抵減由既有輸入與規則處理。服務確認應建期間齊全，跨期先拆分。實際付款日、契約應付日及歸屬日各自獨立。
7. 建立指令、所有預占行及必要的代領授權後先提交再送銀行。FAILED 或 CANCELLED 才釋放失敗預占。逾時保留，成功以實付及明細同交易入帳。v_allocation_posted 依分配顯示應付、實付及未付，v_allocation_balance 再扣在途 in_transit 得可用 available。全額退匯按原交易沖回，已追收者禁止再全額退匯。服務驗證代領授權範圍、有效期及換匯原件。
8. 審理結束可先登錄審理完成狀態，CLOSED 保留給最終結清。逐項清理待辦、準備金及未付與在途金額，再關閉審理單元和案件。獨立追收移交後可繼續。重開按案件、審理單元順序寫 REOPENED 和理由。案件外通知、訴訟移交及跨保單漏件由服務檢查。資料庫只對已匯入的契約、已列對象及申請比對紀錄驗證完整性。

**交易契約。** 採 SERIALIZABLE，按固定順序鎖定案件、審理單元、額度與分配。延後約束留至提交。遇 40001 或 40P01 回滾整筆，重新讀取後以同一冪等鍵有限次重試。提交結果未知先查原鍵。限制直接寫入和 TRUNCATE，禁止事後增補已生效的契約快照或回填虛假登錄時間。

### 組織、團險與理賠派案

**同一位員工可以在出險後調職，理賠也可以轉派其他分公司。** 前者影響團險資格與方案，後者決定誰處理案件。兩條歷程分開記載。通用版與壽險精簡版共用第 15、16 組的 11 張表。

|查詢目的|依據|不能直接推定的事項|
|---|---|---|
|誰是保險公司、團體要保人或經代公司|parties 的 ORG 子型 organizations，加上 party_roles 與特定契約的 policy_roles|企業有業務角色不代表是每張保單的要保人|
|事故當日隸屬哪個單位|party_assignments → organization_units → organizations|目前所屬單位不能替代當時任職|
|當時的單位名稱、分公司及管理層級|unit_names 與 organization_unit_relations|更名不產生新單位，跨法人移轉需新建單位|
|哪些人適用何種方案|group_coverage_units、group_enrollments、enrollment_evidence|任職、具備加保資格及已加保是三項不同事實|
|哪個單位收件、審查及核決|claim_unit_assignments 按 duty_code 分別查詢|不以客戶雇主的部門推定保險公司的承辦單位|

**BR-15　組織與時間。** 組織有自己的主體鍵，單位代碼只在組織內唯一且禁止重用。組織本身不需要另造一個總公司單位。組織為自己擔任業務角色時，可在 party_roles 以自身作為角色所屬組織。只有實際隸屬某單位才新增 party_assignments。單位不重複保存公司名稱、上級名稱或層級深度。直屬關係採單一上級，矩陣式多重管理不在此版本。

- 單位名稱與直接上級採生效點。查詢時只看在資料截止時間前已登錄且已生效的紀錄，依生效日、登錄時間降冪取第一列。上級空值代表已確認為根，無資料則表示未知。以相同基準遞迴取得上級。資料庫拒絕自指及跨組織直接隸屬。服務須鎖定所屬組織，檢查受影響的所有生效區間，拒絕間接循環。
- 任職、角色與加保以起日含、迄日不含處理。當期查詢先取各業務鍵及起日下已知的最新記載，再檢查日期。迄日等於起日表示撤銷錯誤期間。修改起日時，先撤銷舊起日，再另建新期間。禁止更新歷史列，版本鍵須保留。不同單位可兼任，但相同業務鍵下生效期間不可重疊，由服務在同一交易檢查。

**BR-16　團險及派案。** 每一保單版本的保障與單位配對限定一個方案。部門若繼承上級方案，承保時展開實際適用的單位清單，單位調整時依條款建立新版本。正向資格每次理算只採一個加保版本及一個任職版本。本人加保時 member_id 與 insured_id 相同，眷屬加保時前者是提供資格的員工，後者是實際被保人。證明文件透過 enrollment_evidence 逐份關聯。

- 理算在 run_group_basis 留存兩個版本鍵。其觸發器按 GROUP 日期（未另指定時用 claim_calculations.basis_on）與 knowledge_at 檢查保障、被保險人、資格成員、適用單位、有效期間與較新更正。按事故日判定的保障使用採認的事故日。服務須核對團體要保關係、任職性質、眷屬資格與憑據時效。符合單位方案的團險核給前必須有對應依據，無資格或缺件時可保留待查或拒賠結果。一般個人保單不必建立任何單位或加保關係。
- 保險公司的收件、審查、核決用不同的 duty_code。對每案每項職責，以派案生效時刻及當時已知的登錄時間取最新列，空單位表示撤派。服務應驗證單位屬於獲授權的承辦機構，並依實際核決時點檢查承辦人任職和授權。未完成派案前的單純收件仍由送件紀錄保留。

**靜態案例。** 員工甲 3 月 1 日由 A 部轉調 B 部。其眷屬乙 2 月 20 日出險，4 月 10 日申請。理算使用乙的加保紀錄與甲在 A 部的有效任職，採 A 部方案。若退保日正好是 2 月 20 日，當日已不在該段保障內。案件 4 月 12 日由北區改派南區，原理賠決定的團險方案不受影響。若 5 月追溯更正 2 月任職，保留原 run_group_basis 並重新理算，不覆寫原紀錄。

**從 v0.0.2 移轉。** 由已確認的 ORG 主體建立組織。原通用版 party_role_history 可按組織及有效期間移入 party_roles，只有取得歷史單位證據後才能建立任職。壽險版須補登歷史名冊與當時方案。兩版均不可依現職倒填歷史。新增歷史表採追加列與業務期間，不另加更新鎖。

### 審理單元與核定流程

**一個案件可以同時有已賠、待補件和拒賠的審理單元。** 例如一份申請涉及住院、手術、失能三項保障，可以共用一次事故及原件。住院已付款，手術仍待補件，失能可另行申覆。每項審理單元分別估列準備金、理算、核定及追蹤，只有全部審理單元和未清款項都已處理才可結案。

|資料粒度|何時新增|保留的依據|
|---|---|---|
|案件 policy_claims|按保單版本受理|案件幣別、版本及獨立歷程|
|審理單元 claim_review_units|某項保障對特定承保對象需獨立處理|理賠請求項目、主張人、事故、準備金及適用保障。最終權利人另由核定確認|
|理算 claim_calculations|試算、正式計算或重新評估|規則版本、資料截止時間、採用的事件版本、原件、輸入值及各步金額|
|核定 claim_decisions|審核者採納一次理算|一次理算最多作成一次核定。改判即使數字相同仍需新建理算，舊核定不可覆寫|
|給付 awarded_benefits|核准或部分核准後建立履行義務|一次核定可各有一項現金及豁免義務。現金分期再分人，豁免分保費項目及期間|
|支付 payment_instructions → payouts|先預占分配，再記銀行實際入帳|重送沿用冪等鍵。失敗僅留事件，成功才有實付。退匯新增沖正，不刪原交易|

### 設計規則與驗收

**BR-11　理算與時間。** 事件表的 reported_on_date 是首報所載日期。正式理算必須引用當時可知的 incident_revisions，effective_on 表示業務日期，recorded_at 表示登錄時間。每事件同一登錄時刻只能有一筆。以資料截止點落在 [recorded_at, known_until) 的版本為準，空上限表示仍是目前所知。若 1 月 10 日登錄身故日 1 月 1 日，2 月 10 日更正為去年 12 月 31 日，回查 1 月 15 日仍應取得原認定。更正後須重選承保版本及規則，必要時另建對應版本的案件。這種時間追蹤只涵蓋已建模的事實。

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

**BR-13　支付、沖正及回收。** 每筆指令指定一位實收人並預占各分配的理賠幣金額。可再支付額等於未付額減仍在途的預占。服務須鎖定分配，逐項核對實付和指令完整對應、代領權、換匯、金額與冪等鍵。銀行回報不符時保留差異並暫停後續支付。全額退匯按原支付唯一沖正，部分溢付另建應收及分次回收，不能同時全額沖回。準備金沖正增加反向過帳及唯一配對，服務禁止循環或重複扮演原筆與反向筆。回收款獨立對帳，不從原核准額扣回。

### 新增檢視表字典

|檢視表|輸出與用途|
|---|---|
|v_incident_history|revision_id 定位版本，incident_id 定位事件，effective_on 保存當時認定日期，recorded_at 與 known_until 界定認知區間|
|v_calculation_totals|run_id 定位試算，line_total 為步驟合計，manual_total 為人工調整，suggested_amount 為合併結果。步驟與調整全空時建議額為空|
|v_allocation_balance|allocation_id 定位分配，payable 為含加減款應付，paid 為排除全額沖正後的已付，outstanding 為本金及利息未付合計，溢息另記 interest_receivable，in_transit 為在途預占，available 為可再支付。只顯示各筆分配，重審時不得將不同版次直接加總|

### 歷史資料整理

舊 subclaims 需逐案辨識可獨立核賠的項目。1 對 1 時可沿用鍵，多審理單元須先分攤準備金及既付款，禁止複製合計。舊決定需先追查原理算、規則版本與當時輸入。按原期款或豁免建立履行義務，付款須對上原支付指令。缺證資料留在受控暫存區待補，禁止捏造查核時點。按案件及幣別核對準備金、應付、已付、退匯與回收，再切換。以下是空白 schema 的建置文件，不提供原地升級腳本。

**BR-14　通用版擴充。** review_unit_losses 明列審理單元採用的損失，定損及分攤必須屬於此集合。每一調查、補件、申覆或訴訟各一列，終結前可無結果。服務確認終結時間不早於受理，停計按法域合併重疊區間。每筆過帳以唯一來源鍵回查原交易，傳票與借貸分錄同交易建立，延後觸發器按幣別驗證非空且借貸平衡。傳票封存後應禁止追加行。

### 給付場景

理賠從保單案件和審理單元開始。事故申請透過理賠請求項目連到事件。依約到期可直接建立審理單元，無須虛構事故、就醫紀錄或送件。每一審理單元獨立核定。**下列非醫療給付均可在住院、病房、診斷、手術、量表及收據表完全空白時完成核定。**

|給付情境|要保存的獨立事實|核定與執行|
|---|---|---|
|一般身故、宣告死亡、喪葬費用|事件記死亡日，`death_findings` 逐次登錄通報、證明或宣告及撤銷。宣告所定死亡日與查證時間分開|用 `decision_deaths` 指定採信版本。喪葬若依實支核付，費用證明與限額計算回查理算來源|
|意外身故或傷害|受傷和死亡可分兩個日期，`incident_links` 串聯事件，`incident_causes` 逐筆記成因|不同保障分案，`decision_causes` 分別記各原因是否採信，不能由身故分類直接推定意外責任|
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
- **BR-04　醫療。** 已確認一次事故可有多次住院，無須追蹤轉診流程。假設一次住院、評估、處置或收據各對應一位事故關係人。一張醫療收據限同一人同一事故，可涵蓋多次住院及門急診。量表版次只在量表內唯一，指標碼只在特定版本內有意義。數值的單位由該版指標規範決定。
- **BR-05　契約與核定。** 每一案件適用一個固定保單版本，個案可另約理賠幣別。契約內一個保障可含多種給付。申請的給付與實際建立的審理單元可不同。同一審理單元限一個到期基準及一個適用成員期間，有多段資格需分案。成員憑證可跨多段期間。同一理算至多一筆裁定，改判新增裁定。
- **BR-06　採信及履行。** 每次核定至多採信一份最終死亡查證及一份到期生存查核。兩位受查人應分案。成因、失能、長照、保費項目與投資成交均可多筆。單一成交限歸屬一次裁定。
- **BR-07　受益與支付。** 同一次裁定對每位權利人作一項最終資格認定。每一期對同一權利人一筆分配。已核定期款可分次撥付或合併撥付，單筆支付只有一名實收人。調整明細鍵僅在個別分配下唯一。

- **BR-08　產險。** 受損者與責任方各自使用主體鍵。每項損失只屬一位受損者，至多指定一件受損財物。同一財物可有不同權利人的損失。列明標的由保單版本下各項保障的承保關聯取得，實際保障與除外條款仍以契約核對。核損額使用案件理賠幣別。

- **BR-09　保險標的。** 每一項保障屬於一個保單版本，版內的保障項次唯一。每一標的恰有一個子型，可跨多個保障沿用。同一具名主體或財物只登錄一個相應的直接標的。責任範圍與利益參照只在所屬主體內唯一。群體規則鍵識別完整且不可變的資格定義。每一審理單元核定一個保障、標的與給付項目組合，同一組合可有多個審理單元。

- **BR-10　多來源憑據。** 每份文件、訊息或通報按來源及版次獨立登錄。每筆查證可引用多份憑據，每份憑據也可支持多項事實。以下採用「來源、外部紀錄鍵、版本鍵」共同識別一份原件版本的假設，外部紀錄鍵只需在該來源內能定位文件。版本鍵只在該文件內有意義。

<a id="locking"></a>

### 通用更新鎖與業務版次

|欄位|用途|何時變更|
|---|---|---|
|lock_version|同一列的樂觀鎖，bigint 必填，預設 1|每次成功更新加一，無須也不可用它辨識歷史文件|
|evidence_records.version_ref|來源原件版本|收到更正版本時新增憑據|
|policy_versions.version_code|保單契約版次|條款或承保內容改版時另建版本|
|assessment_metrics.version_code|量表計分標準版次|量表規則改版時登錄新版指標|

**按寫入方式配置。** 以下列出可更新表。完整 201 張表各自的寫入規則見第 3 節。

|方式|適用對象|資料庫與寫入端的責任|
|---|---|---|
|可更新，21 表|parties、persons、evidence_sources、evidence_types、claim_submissions、submission_items、incidents、incident_parties、medical_encounters、ward_segments、procedures、assessments、assessment_results、medical_receipts、receipt_lines、risk_objects、policy_claims、claim_review_units、benefit_due_events、member_eligibility、losses|逐列加 lock_version。資料庫檢查初值及遞增值並禁止直接刪除。寫入端比對原版次、禁止修改識別鍵，結案後不得改寫已採信事實|
|配對增刪，16 表|以第 3 節列明的父列為準|配對禁止 UPDATE。新增或移除時，服務先以原版次更新父列，再同交易增刪配對。改掛涉及兩個父列時，依鍵排序並檢查兩者。incident_links 以 prior_id 對應的事故為管理端|
|僅新增，164 表|來源版本、查證及核定歷程、契約快照、準備金異動、已核定款項及支付等|拒絕 UPDATE 和 DELETE。改判或改版須建立新紀錄，已定案的引用集合也不得任意補掛。舊交易的更正依業務沖正或外部帳務更正程序處理|

**更新範例。** $1 為住院鍵，$2 為讀取時取得的原版次，$3 為出院日。參數需由呼叫端繫結，以下為單獨的操作範例。

```sql
update medical_encounters
   set ended_on = $3,
       lock_version = $2::bigint + 1
 where encounter_id = $1
   and lock_version = $2::bigint
returning lock_version;
```

兩位承辦人均讀到第 4 版，第一筆成功後回傳 5。另一筆仍用 4 更新時，通常影響零列，表示版本已變或資料不存在。整筆交易須回滾，重新讀取並核對差異。若收到序列化失敗也須重新檢查，不能自行改用新版本逕行覆寫。

**邊界。** 觸發器不能識別呼叫端是否真的帶了原版次條件。若直接以資料庫現值加一且省略原版次比對，仍可能覆蓋他人更新。服務必須統一執行條件更新並驗證恰好一列，限制繞過服務的直接寫入權。多列及跨表規則仍需交易保護，配對觸發器不會自動增加父列版次。僅新增的資料如已被判定有誤，不得自行刪除重建或編造原件版本。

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

`policy_versions` → `policy_coverages` → `coverage_subjects` → `insured_subjects`。完整分圖及字典見第 3、4 組，審理單元及群體資格見第 5、10、11 組。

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

一行 receipt_lines 可經 receipt_line_encounters 連到多次 medical_encounters。reported_care_code 留存原件分類，缺少實際配對時仍算待查。申請經 item_receipt_lines 引用原件行，無收據的住院日額仍可用 item_stays 指定住院。

**檢視表 v_receipt_care** 每張醫療收據一列，以下均為查詢輸出。

|欄位|型別|用途與必要性|
|---|---|---|
|receipt_ref|text|定位原收據|
|care_scope|text|INPATIENT、NON_INPATIENT、MIXED、UNKNOWN，辨別純住院、純非住院、兩者兼有及待查。已有兩類證據即為混合，其餘有未知行則待查|
|stay_count|bigint|不同已連住院數，避免把同次住院的多筆費用重複計數|
|unresolved_lines|bigint|未連實際就醫的費用行數。空收據為零行且分類未知|
|mismatched_lines|bigint|收據與住院的事故關係人不符的行數，供追查錯配|

### 事故、主體與財物

`incidents` 僅保存事故鍵與日期。`incident_parties.party_id` 參照 `parties.party_id`，允許個人和組織同時參與。醫療、身故與失能引用 `incident_party_id` 來識別事件中的特定人。生存查核以同名 `party_id` 參照自然人子表。契約到期對象則參照通用主體。車、建物及貨物在 `risk_objects`，不可編成虛構法人。

例如公司甲的車撞壞公司乙的倉庫並造成一人受傷。事故一列，兩家公司與傷者各一列事故關係人，另記所涉駕駛。車與倉庫各有一筆財物。車損、倉庫受損、人傷各建一筆損失。第三人倉庫無須列入甲的承保清單。只有傷者的費用會引用醫療收據。倉庫維修發票由核損憑據回查。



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
|[1　主體與組織](#fig-1)|[逐欄說明](#dict-1)|[候選鍵](#nf-1)|
|[2　憑據與身分查證](#fig-2)|[逐欄說明](#dict-2)|[候選鍵](#nf-2)|
|[3　契約與承保對象](#fig-3)|[逐欄說明](#dict-3)|[候選鍵](#nf-3)|
|[4　險種、附約與給付項目](#fig-4)|[逐欄說明](#dict-4)|[候選鍵](#nf-4)|
|[5　團險與方案](#fig-5)|[逐欄說明](#dict-5)|[候選鍵](#nf-5)|
|[6　給付規則與判準](#fig-6)|[逐欄說明](#dict-6)|[候選鍵](#nf-6)|
|[7　限額設定](#fig-7)|[逐欄說明](#dict-7)|[候選鍵](#nf-7)|
|[8　受理與分案](#fig-8)|[逐欄說明](#dict-8)|[候選鍵](#nf-8)|
|[9　事故與成因](#fig-9)|[逐欄說明](#dict-9)|[候選鍵](#nf-9)|
|[10　審理單元與派案](#fig-10)|[逐欄說明](#dict-10)|[候選鍵](#nf-10)|
|[11　承保效力與資格](#fig-11)|[逐欄說明](#dict-11)|[候選鍵](#nf-11)|
|[12　補件與給付期限](#fig-12)|[逐欄說明](#dict-12)|[候選鍵](#nf-12)|
|[13　準備金](#fig-13)|[逐欄說明](#dict-13)|[候選鍵](#nf-13)|
|[14　專項查證](#fig-14)|[逐欄說明](#dict-14)|[候選鍵](#nf-14)|
|[15　診療及臨床事實](#fig-15)|[逐欄說明](#dict-15)|[候選鍵](#nf-15)|
|[16　收據與費用歸屬](#fig-16)|[逐欄說明](#dict-16)|[候選鍵](#nf-16)|
|[17　損失與責任](#fig-17)|[逐欄說明](#dict-17)|[候選鍵](#nf-17)|
|[18　給付要件認定](#fig-18)|[逐欄說明](#dict-18)|[候選鍵](#nf-18)|
|[19　理算基準與採信](#fig-19)|[逐欄說明](#dict-19)|[候選鍵](#nf-19)|
|[20　理算與前項給付](#fig-20)|[逐欄說明](#dict-20)|[候選鍵](#nf-20)|
|[21　覆核與例外](#fig-21)|[逐欄說明](#dict-21)|[候選鍵](#nf-21)|
|[22　核賠與通知](#fig-22)|[逐欄說明](#dict-22)|[候選鍵](#nf-22)|
|[23　給付權利與義務](#fig-23)|[逐欄說明](#dict-23)|[候選鍵](#nf-23)|
|[24　分期與分配](#fig-24)|[逐欄說明](#dict-24)|[候選鍵](#nf-24)|
|[25　遲延利息](#fig-25)|[逐欄說明](#dict-25)|[候選鍵](#nf-25)|
|[26　付款與退匯](#fig-26)|[逐欄說明](#dict-26)|[候選鍵](#nf-26)|
|[27　追收與抵銷](#fig-27)|[逐欄說明](#dict-27)|[候選鍵](#nf-27)|
|[28　會計與結案後複查](#fig-28)|[逐欄說明](#dict-28)|[候選鍵](#nf-28)|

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
    text gender_code "證載性別碼"
    bigint lock_version "更新鎖版次"
  }
  party_identifiers["party_identifiers　主體識別資料"] {
    uuid party_id PK, FK "持有人"
    text identifier_scheme PK "證件制度碼"
    text identifier_value PK "標準化識別號碼"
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
    text role_code PK "業務角色"
    date valid_from PK "起始日"
    timestamptz recorded_at PK "登錄時間"
    date valid_until "終止首日"
  }
  party_assignments["party_assignments　任職及成員歸屬"] {
    uuid assignment_id PK "任職版本鍵"
    uuid party_id FK, UK "人員鍵"
    uuid unit_id FK, UK "所屬單位"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|
|自然人|[`persons`](#tbl-persons)|[圖 1](#fig-1)|
|主體識別資料|[`party_identifiers`](#tbl-party_identifiers)|[圖 1](#fig-1)|
|組織|[`organizations`](#tbl-organizations)|[圖 1](#fig-1)|
|組織單位|[`organization_units`](#tbl-organization_units)|[圖 1](#fig-1)|
|單位名稱|[`unit_names`](#tbl-unit_names)|[圖 1](#fig-1)|
|單位關聯|[`organization_unit_relations`](#tbl-organization_unit_relations)|[圖 1](#fig-1)|
|組織角色|[`party_roles`](#tbl-party_roles)|[圖 1](#fig-1)|
|任職及成員歸屬|[`party_assignments`](#tbl-party_assignments)|[圖 1](#fig-1)|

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
    text type_code PK "類型碼"
    text type_name "類型名稱"
    bigint lock_version "更新鎖版次"
  }
  evidence_records["evidence_records　來源憑據"] {
    uuid evidence_id PK "來源憑據鍵"
    text source_code FK, UK "來源代碼"
    text source_ref UK "外部紀錄鍵"
    text version_ref UK "來源版本鍵"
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
    text identifier_value "來源號碼比對值"
    date birth_date "來源所載生日"
    text gender_code "來源所載性別"
  }
  identity_reviews["identity_reviews　身分查證結果"] {
    uuid identity_entry_id PK, FK "來源鍵"
    timestamptz reviewed_at PK "裁定時間"
    uuid party_id FK "核定主體"
    text reviewer_ref "覆核人"
    text reason "裁定依據"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|憑據來源|[`evidence_sources`](#tbl-evidence_sources)|[圖 2](#fig-2)|
|憑據類別|[`evidence_types`](#tbl-evidence_types)|[圖 2](#fig-2)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|待查證身分記載|[`identity_evidence`](#tbl-identity_evidence)|[圖 2](#fig-2)|
|身分查證結果|[`identity_reviews`](#tbl-identity_reviews)|[圖 2](#fig-2)|
|身分查證憑據|[`identity_review_evidence`](#tbl-identity_review_evidence)|[圖 2](#fig-2)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|

<a id="fig-3"></a>

### 3　契約與承保對象

先確定保單版本、契約關係人及承保對象。 [查閱欄位](#dict-3)

```mermaid
erDiagram
  direction TB
  parties["parties　主體"]
  policy_versions["policy_versions　保險契約版本"] {
    text policy_version_ref PK "版本鍵"
    text policy_ref UK "保單識別"
    text version_code UK "版次"
  }
  policy_roles["policy_roles　保險契約關係人"] {
    text policy_version_ref PK, FK "版本鍵"
    uuid party_id PK, FK "主體鍵"
    text role_code PK "契約角色"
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
  policy_versions ||--o{ policy_roles : "版本鍵"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|保險契約版本|[`policy_versions`](#tbl-policy_versions)|[圖 3](#fig-3)|
|保險契約關係人|[`policy_roles`](#tbl-policy_roles)|[圖 3](#fig-3)|
|實體財物|[`risk_objects`](#tbl-risk_objects)|[圖 3](#fig-3)|
|保險標的|[`insured_subjects`](#tbl-insured_subjects)|[圖 3](#fig-3)|
|主體標的|[`subject_parties`](#tbl-subject_parties)|[圖 3](#fig-3)|
|財物標的|[`subject_properties`](#tbl-subject_properties)|[圖 3](#fig-3)|
|法律責任標的|[`subject_liabilities`](#tbl-subject_liabilities)|[圖 3](#fig-3)|
|經濟利益標的|[`subject_interests`](#tbl-subject_interests)|[圖 3](#fig-3)|
|群體標的|[`subject_groups`](#tbl-subject_groups)|[圖 3](#fig-3)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|

<a id="fig-4"></a>

### 4　險種、附約與給付項目

由契約組成查到適用條款、承保對象與給付項次。 [查閱欄位](#dict-4)

```mermaid
erDiagram
  direction TB
  insured_subjects["insured_subjects　保險標的"]
  policy_versions["policy_versions　保險契約版本"]
  policy_coverages["policy_coverages　承保項目"] {
    uuid coverage_id PK "承保項目鍵"
    text policy_version_ref FK, UK "契約版本"
    text coverage_scope "保障範圍"
    text coverage_ref UK "版內保障項次"
    text component_kind "承保項目類型"
    text product_version_ref "商品或條款版鍵"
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
    uuid coverage_id PK, FK "承保項目鍵"
    date effective_on PK "效力起日"
    timestamptz recorded_at PK "入庫時間"
    text status_code "效力狀態"
  }
  benefit_types["benefit_types　給付種類"] {
    text benefit_code PK "給付種類碼"
    text benefit_name "顯示名稱"
  }
  coverage_benefits["coverage_benefits　保險給付項目"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK "給付項次"
    text benefit_code FK "給付種類"
    text terms_ref "約定版本"
    text expense_pool "實支共用範圍"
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
  policy_versions ||..o{ policy_coverages : "契約版本"
  policy_coverages ||--o{ coverage_subjects : "承保項目鍵"
  insured_subjects ||--o{ coverage_subjects : "標的鍵"
  policy_coverages ||--o{ coverage_relations : "承保項目鍵"
  policy_coverages ||--o{ coverage_relations : "被作用項次"
  policy_coverages ||--o{ coverage_effectivity : "承保項目鍵"
  policy_coverages ||--o{ coverage_benefits : "承保項目鍵"
  benefit_types ||..o{ coverage_benefits : "給付種類"
  policy_coverages ||--o{ benefit_term_applications : "修改條款"
  coverage_benefits ||--o{ benefit_term_applications : "保險給付項目複合鍵"
  coverage_subjects ||--o{ benefit_subjects : "承保對象複合鍵"
  coverage_benefits ||--o{ benefit_subjects : "保險給付項目複合鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|承保項目|[`policy_coverages`](#tbl-policy_coverages)|[圖 4](#fig-4)|
|承保對象|[`coverage_subjects`](#tbl-coverage_subjects)|[圖 4](#fig-4)|
|承保項目關聯|[`coverage_relations`](#tbl-coverage_relations)|[圖 4](#fig-4)|
|承保效力異動|[`coverage_effectivity`](#tbl-coverage_effectivity)|[圖 4](#fig-4)|
|給付種類|[`benefit_types`](#tbl-benefit_types)|[圖 4](#fig-4)|
|保險給付項目|[`coverage_benefits`](#tbl-coverage_benefits)|[圖 4](#fig-4)|
|給付條款適用|[`benefit_term_applications`](#tbl-benefit_term_applications)|[圖 4](#fig-4)|
|給付適用對象|[`benefit_subjects`](#tbl-benefit_subjects)|[圖 4](#fig-4)|
|保險標的|[`insured_subjects`](#tbl-insured_subjects)|[圖 3](#fig-3)|
|保險契約版本|[`policy_versions`](#tbl-policy_versions)|[圖 3](#fig-3)|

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
  group_exclusions["group_exclusions　團險資格排除"] {
    uuid run_id PK, FK "理算版本鍵"
    text reason "排除依據"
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
  claim_calculations ||--o| group_exclusions : "理算版本鍵"
  coverage_benefits ||--o{ plan_benefits : "保險給付項目複合鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|團險承保單位|[`group_coverage_units`](#tbl-group_coverage_units)|[圖 5](#fig-5)|
|團險加退保|[`group_enrollments`](#tbl-group_enrollments)|[圖 5](#fig-5)|
|加退保憑據|[`enrollment_evidence`](#tbl-enrollment_evidence)|[圖 5](#fig-5)|
|團險資格排除|[`group_exclusions`](#tbl-group_exclusions)|[圖 5](#fig-5)|
|團險方案給付|[`plan_benefits`](#tbl-plan_benefits)|[圖 5](#fig-5)|
|理賠理算|[`claim_calculations`](#tbl-claim_calculations)|[圖 19](#fig-19)|
|保險給付項目|[`coverage_benefits`](#tbl-coverage_benefits)|[圖 4](#fig-4)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|組織單位|[`organization_units`](#tbl-organization_units)|[圖 1](#fig-1)|
|自然人|[`persons`](#tbl-persons)|[圖 1](#fig-1)|
|承保項目|[`policy_coverages`](#tbl-policy_coverages)|[圖 4](#fig-4)|

<a id="fig-6"></a>

### 6　給付規則與判準

沿目標項目及規則版本找出應查的前項給付。 [查閱欄位](#dict-6)

```mermaid
erDiagram
  direction TB
  coverage_benefits["coverage_benefits　保險給付項目"]
  policy_coverages["policy_coverages　承保項目"]
  calculation_rule_versions["calculation_rule_versions　理算規則版本"] {
    uuid rule_version_id PK "規則版本鍵"
    text rule_code UK "規則碼"
    text version_code UK "規則版次"
    date valid_from "生效首日"
    date valid_until "失效首日"
    timestamptz recorded_at "登錄時點"
    text artifact_ref "規則原件參照"
  }
  benefit_rules["benefit_rules　保險給付規則"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    uuid rule_version_id PK, FK "規則版本"
  }
  rule_modifiers["rule_modifiers　規則包修改條款"] {
    uuid rule_version_id PK, FK "版本鍵"
    uuid modifier_id PK, FK "條款鍵"
  }
  benefit_criteria["benefit_criteria　給付要件"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    text criterion_ref PK "不可變的條款判準版本"
  }
  criterion_outcomes["criterion_outcomes　判準允許結果"] {
    text criterion_ref PK "不可變的條款判準版本"
    text result_code PK "分類或符合性代碼"
  }
  benefit_coordination_rules["benefit_coordination_rules　給付項目協調規則"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    uuid rule_version_id PK, FK "對應條款的理算規則版本"
    text mode_code "指定差額、擇高、互斥或給付終止"
  }
  benefit_dependencies["benefit_dependencies　給付項目間的扣抵與互斥"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    uuid rule_version_id PK, FK "對應條款的理算規則版本"
    uuid source_coverage_id PK, FK "須查核的來源承保項目"
    text source_benefit_ref PK, FK "須查核的來源給付項次"
  }
  benefit_deadline_rules["benefit_deadline_rules　給付期限規則"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    text rule_ref PK "含法域"
  }
  required_reviews["required_reviews　必要覆核"] {
    uuid rule_version_id PK, FK "規則包"
    text stage_code PK "關卡碼"
  }
  expense_caps["expense_caps　純實支給付項目"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
  }
  calculation_rule_versions ||--o{ benefit_rules : "規則版本"
  coverage_benefits ||--o{ benefit_rules : "保險給付項目複合鍵"
  calculation_rule_versions ||--o{ rule_modifiers : "版本鍵"
  policy_coverages ||--o{ rule_modifiers : "條款鍵"
  coverage_benefits ||--o{ benefit_criteria : "保險給付項目複合鍵"
  benefit_rules ||--o| benefit_coordination_rules : "保險給付規則複合鍵"
  benefit_coordination_rules ||--o{ benefit_dependencies : "給付項目協調規則複合鍵"
  coverage_benefits ||--o{ benefit_dependencies : "保險給付項目複合鍵"
  coverage_benefits ||--o{ benefit_deadline_rules : "保險給付項目複合鍵"
  calculation_rule_versions ||--o{ required_reviews : "規則包"
  coverage_benefits ||--o| expense_caps : "保險給付項目複合鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|理算規則版本|[`calculation_rule_versions`](#tbl-calculation_rule_versions)|[圖 6](#fig-6)|
|保險給付規則|[`benefit_rules`](#tbl-benefit_rules)|[圖 6](#fig-6)|
|規則包修改條款|[`rule_modifiers`](#tbl-rule_modifiers)|[圖 6](#fig-6)|
|給付要件|[`benefit_criteria`](#tbl-benefit_criteria)|[圖 6](#fig-6)|
|判準允許結果|[`criterion_outcomes`](#tbl-criterion_outcomes)|[圖 6](#fig-6)|
|給付項目協調規則|[`benefit_coordination_rules`](#tbl-benefit_coordination_rules)|[圖 6](#fig-6)|
|給付項目間的扣抵與互斥|[`benefit_dependencies`](#tbl-benefit_dependencies)|[圖 6](#fig-6)|
|給付期限規則|[`benefit_deadline_rules`](#tbl-benefit_deadline_rules)|[圖 6](#fig-6)|
|必要覆核|[`required_reviews`](#tbl-required_reviews)|[圖 6](#fig-6)|
|純實支給付項目|[`expense_caps`](#tbl-expense_caps)|[圖 6](#fig-6)|
|保險給付項目|[`coverage_benefits`](#tbl-coverage_benefits)|[圖 4](#fig-4)|
|承保項目|[`policy_coverages`](#tbl-policy_coverages)|[圖 4](#fig-4)|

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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|限額制度|[`limit_programs`](#tbl-limit_programs)|[圖 7](#fig-7)|
|限額歸屬範圍|[`limit_scopes`](#tbl-limit_scopes)|[圖 7](#fig-7)|
|限額帳戶|[`limit_accounts`](#tbl-limit_accounts)|[圖 7](#fig-7)|
|給付適用限額|[`coverage_limits`](#tbl-coverage_limits)|[圖 7](#fig-7)|
|保險給付項目|[`coverage_benefits`](#tbl-coverage_benefits)|[圖 4](#fig-4)|
|申報事故|[`incidents`](#tbl-incidents)|[圖 9](#fig-9)|
|保險標的|[`insured_subjects`](#tbl-insured_subjects)|[圖 3](#fig-3)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|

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
  policy_versions["policy_versions　保險契約版本"]
  claim_submissions["claim_submissions　理賠申請"] {
    uuid submission_id PK "送件鍵"
    timestamptz received_at "收件時間"
    bigint lock_version "更新鎖版次"
  }
  submission_items["submission_items　理賠請求項目"] {
    uuid item_id PK "理賠請求項目鍵"
    uuid submission_id FK "送件鍵"
    text request_code "申請分類"
    bigint lock_version "更新鎖版次"
  }
  item_parties["item_parties　請求項目關係人"] {
    uuid item_id PK, FK "理賠請求項目鍵"
    uuid party_id PK, FK "主體鍵"
    text role_code PK "申請角色"
  }
  item_evidence["item_evidence　請求項目憑據"] {
    uuid item_id PK, FK "理賠請求項目鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  policy_claims["policy_claims　理賠案件"] {
    uuid claim_id PK "案件鍵"
    text policy_version_ref FK "承保版本鍵"
    text currency_code "理賠幣別"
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
    text reason "原因"
  }
  claim_submissions ||..o{ submission_items : "送件鍵"
  submission_items ||--o{ item_parties : "理賠請求項目鍵"
  parties ||--o{ item_parties : "主體鍵"
  submission_items ||--o{ item_evidence : "理賠請求項目鍵"
  evidence_records ||--o{ item_evidence : "來源憑據鍵"
  policy_versions ||..o{ policy_claims : "承保版本鍵"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|理賠申請|[`claim_submissions`](#tbl-claim_submissions)|[圖 8](#fig-8)|
|理賠請求項目|[`submission_items`](#tbl-submission_items)|[圖 8](#fig-8)|
|請求項目關係人|[`item_parties`](#tbl-item_parties)|[圖 8](#fig-8)|
|請求項目憑據|[`item_evidence`](#tbl-item_evidence)|[圖 8](#fig-8)|
|理賠案件|[`policy_claims`](#tbl-policy_claims)|[圖 8](#fig-8)|
|請求項目分案|[`claim_item_assignments`](#tbl-claim_item_assignments)|[圖 8](#fig-8)|
|案件關聯|[`claim_links`](#tbl-claim_links)|[圖 8](#fig-8)|
|案件採用身分查證|[`claim_identities`](#tbl-claim_identities)|[圖 8](#fig-8)|
|案件比對對象|[`claim_targets`](#tbl-claim_targets)|[圖 8](#fig-8)|
|案件狀態異動|[`claim_events`](#tbl-claim_events)|[圖 8](#fig-8)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|身分查證結果|[`identity_reviews`](#tbl-identity_reviews)|[圖 2](#fig-2)|
|保險標的|[`insured_subjects`](#tbl-insured_subjects)|[圖 3](#fig-3)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|
|保險契約版本|[`policy_versions`](#tbl-policy_versions)|[圖 3](#fig-3)|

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
    text role_code PK "事故角色"
  }
  incident_categories["incident_categories　事故類別"] {
    uuid incident_id PK, FK "事故鍵"
    text category_code PK "性質碼"
  }
  incident_causes["incident_causes　事故原因"] {
    uuid incident_id PK, FK "事故鍵"
    text cause_code PK "成因碼"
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
  incidents ||--o{ incident_causes : "事故鍵"
  submission_items ||--o{ item_incidents : "理賠請求項目鍵"
  incidents ||--o{ item_incidents : "事故鍵"
  incidents ||--o{ incident_links : "先行事件"
  incidents ||--o{ incident_links : "後續事件"
  incidents ||..o{ incident_revisions : "事件鍵"
  incident_revisions ||--o{ revision_causes : "版本鍵"
  incident_revisions ||--o{ revision_evidence : "認定鍵"
  evidence_records ||--o{ revision_evidence : "來源憑據鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|申報事故|[`incidents`](#tbl-incidents)|[圖 9](#fig-9)|
|事故關係人|[`incident_parties`](#tbl-incident_parties)|[圖 9](#fig-9)|
|事故角色|[`incident_roles`](#tbl-incident_roles)|[圖 9](#fig-9)|
|事故類別|[`incident_categories`](#tbl-incident_categories)|[圖 9](#fig-9)|
|事故原因|[`incident_causes`](#tbl-incident_causes)|[圖 9](#fig-9)|
|請求項目與事故|[`item_incidents`](#tbl-item_incidents)|[圖 9](#fig-9)|
|事故關聯|[`incident_links`](#tbl-incident_links)|[圖 9](#fig-9)|
|事故版本|[`incident_revisions`](#tbl-incident_revisions)|[圖 9](#fig-9)|
|事故版本原因|[`revision_causes`](#tbl-revision_causes)|[圖 9](#fig-9)|
|事故版本憑據|[`revision_evidence`](#tbl-revision_evidence)|[圖 9](#fig-9)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|
|理賠請求項目|[`submission_items`](#tbl-submission_items)|[圖 8](#fig-8)|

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
    text reason "原因"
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
  policy_claims ||..o{ claim_review_units : "案件鍵"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|給付審理事由|[`benefit_occurrences`](#tbl-benefit_occurrences)|[圖 10](#fig-10)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|請求與審理單元|[`item_review_units`](#tbl-item_review_units)|[圖 10](#fig-10)|
|理賠請求人|[`review_unit_claimants`](#tbl-review_unit_claimants)|[圖 10](#fig-10)|
|審理單元與事故|[`review_unit_incidents`](#tbl-review_unit_incidents)|[圖 10](#fig-10)|
|第三人傷者|[`affected_parties`](#tbl-affected_parties)|[圖 10](#fig-10)|
|到期給付基準|[`benefit_due_events`](#tbl-benefit_due_events)|[圖 10](#fig-10)|
|案件承辦單位|[`claim_unit_assignments`](#tbl-claim_unit_assignments)|[圖 10](#fig-10)|
|審理單元狀態異動|[`review_unit_events`](#tbl-review_unit_events)|[圖 10](#fig-10)|
|審理單元限額歸屬|[`review_unit_scopes`](#tbl-review_unit_scopes)|[圖 10](#fig-10)|
|給付適用對象|[`benefit_subjects`](#tbl-benefit_subjects)|[圖 4](#fig-4)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|事故關係人|[`incident_parties`](#tbl-incident_parties)|[圖 9](#fig-9)|
|申報事故|[`incidents`](#tbl-incidents)|[圖 9](#fig-9)|
|限額制度|[`limit_programs`](#tbl-limit_programs)|[圖 7](#fig-7)|
|限額歸屬範圍|[`limit_scopes`](#tbl-limit_scopes)|[圖 7](#fig-7)|
|組織單位|[`organization_units`](#tbl-organization_units)|[圖 1](#fig-1)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|
|理賠案件|[`policy_claims`](#tbl-policy_claims)|[圖 8](#fig-8)|
|理賠請求項目|[`submission_items`](#tbl-submission_items)|[圖 8](#fig-8)|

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
    text reason "說明"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|承保比對結果|[`coverage_assessments`](#tbl-coverage_assessments)|[圖 11](#fig-11)|
|成員承保資格|[`member_eligibility`](#tbl-member_eligibility)|[圖 11](#fig-11)|
|成員資格憑據|[`member_eligibility_evidence`](#tbl-member_eligibility_evidence)|[圖 11](#fig-11)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|
|理賠案件|[`policy_claims`](#tbl-policy_claims)|[圖 8](#fig-8)|
|理賠請求項目|[`submission_items`](#tbl-submission_items)|[圖 8](#fig-8)|

<a id="fig-12"></a>

### 12　補件與給付期限

逐項追蹤文件、齊備判斷及起算憑據。 [查閱欄位](#dict-12)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  document_requirements["document_requirements　理賠應備文件"] {
    uuid requirement_id PK "追溯同一項要求"
    uuid review_unit_id FK, UK "審理單元鍵"
    text requirement_ref UK "在審理單元內識別需求與補件輪次"
    timestamptz requested_at "確定本次補件何時提出"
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
  claim_review_units ||..o{ document_requirements : "審理單元鍵"
  document_requirements ||..o{ requirement_assessments : "追溯同一項要求"
  requirement_assessments ||--o{ requirement_evidence : "串接該次文件判斷的依據"
  evidence_records ||--o{ requirement_evidence : "來源憑據鍵"
  claim_review_units ||..o{ completeness_assessments : "審理單元鍵"
  completeness_assessments ||..o{ claim_deadlines : "固定期限引用的齊備快照"
  claim_deadlines ||--o{ deadline_evidence : "適用的期限版本"
  evidence_records ||--o{ deadline_evidence : "來源憑據鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|理賠應備文件|[`document_requirements`](#tbl-document_requirements)|[圖 12](#fig-12)|
|文件需求審查|[`requirement_assessments`](#tbl-requirement_assessments)|[圖 12](#fig-12)|
|文件審查憑據|[`requirement_evidence`](#tbl-requirement_evidence)|[圖 12](#fig-12)|
|文件齊備認定|[`completeness_assessments`](#tbl-completeness_assessments)|[圖 12](#fig-12)|
|理賠期限|[`claim_deadlines`](#tbl-claim_deadlines)|[圖 12](#fig-12)|
|期限認定憑據|[`deadline_evidence`](#tbl-deadline_evidence)|[圖 12](#fig-12)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|

<a id="fig-13"></a>

### 13　準備金

由估列用途追查各筆增減及沖回。 [查閱欄位](#dict-13)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  reserve_categories["reserve_categories　準備金類別"] {
    text category_code PK "準備金分類"
    text cost_type "成本性質"
  }
  claim_reserve_lines["claim_reserve_lines　個案賠款準備金明細"] {
    uuid reserve_line_id PK "準備金明細鍵"
    uuid review_unit_id FK, UK "審理單元鍵"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|準備金類別|[`reserve_categories`](#tbl-reserve_categories)|[圖 13](#fig-13)|
|個案賠款準備金明細|[`claim_reserve_lines`](#tbl-claim_reserve_lines)|[圖 13](#fig-13)|
|準備金異動|[`reserve_movements`](#tbl-reserve_movements)|[圖 13](#fig-13)|
|準備金沖正|[`reserve_reversals`](#tbl-reserve_reversals)|[圖 13](#fig-13)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|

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
    text criterion_ref "版本化判準"
    text result_code "認定結果"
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
  functional_findings ||--o{ functional_finding_evidence : "認定鍵"
  evidence_records ||--o{ functional_finding_evidence : "來源憑據鍵"
  persons ||..o{ survival_checks : "查核對象"
  survival_checks ||--o{ survival_check_evidence : "查核鍵"
  evidence_records ||--o{ survival_check_evidence : "來源憑據鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|身故查證|[`death_findings`](#tbl-death_findings)|[圖 14](#fig-14)|
|身故查證憑據|[`death_finding_evidence`](#tbl-death_finding_evidence)|[圖 14](#fig-14)|
|失能及長照認定|[`functional_findings`](#tbl-functional_findings)|[圖 14](#fig-14)|
|失能及長照認定憑據|[`functional_finding_evidence`](#tbl-functional_finding_evidence)|[圖 14](#fig-14)|
|生存查證|[`survival_checks`](#tbl-survival_checks)|[圖 14](#fig-14)|
|生存查證憑據|[`survival_check_evidence`](#tbl-survival_check_evidence)|[圖 14](#fig-14)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|事故關係人|[`incident_parties`](#tbl-incident_parties)|[圖 9](#fig-9)|
|自然人|[`persons`](#tbl-persons)|[圖 1](#fig-1)|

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
    text ward_code "病房類別"
    bigint lock_version "更新鎖版次"
  }
  item_stays["item_stays　請求項目與住院"] {
    uuid item_id PK, FK "理賠請求項目鍵"
    uuid encounter_id PK, FK "住院鍵"
  }
  diagnoses["diagnoses　診斷"] {
    uuid incident_party_id PK, FK "事故鍵"
    text diagnosis_code PK "診斷碼"
    date confirmed_on PK "確診日"
  }
  diagnosis_evidence["diagnosis_evidence　診斷憑據"] {
    uuid incident_party_id PK, FK "事故關係人鍵"
    text diagnosis_code PK, FK "診斷碼"
    date confirmed_on PK, FK "確診日"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  diagnosis_versions["diagnosis_versions　診斷版本"] {
    uuid fact_version_id PK "固定當時採信的診斷版本"
    text fact_ref UK "同一診斷歷次更正共用來源鍵"
    uuid incident_party_id FK "定位事故關係人"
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
    text procedure_code "處置碼"
    date performed_on "實施日"
    bigint lock_version "更新鎖版次"
  }
  assessments["assessments　臨床評估"] {
    uuid assessment_id PK "評估鍵"
    uuid incident_party_id FK "事故鍵"
    date assessed_on "評估日"
    bigint lock_version "更新鎖版次"
  }
  assessment_metrics["assessment_metrics　量表指標"] {
    text instrument_code PK "量表碼"
    text version_code PK "版次"
    text metric_code PK "指標碼"
  }
  assessment_results["assessment_results　量測結果"] {
    uuid assessment_id PK, FK "評估鍵"
    text instrument_code PK, FK "量表碼"
    text version_code PK, FK "版次"
    text metric_code PK, FK "指標碼"
    numeric measured_value "實測數值"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|就醫紀錄|[`medical_encounters`](#tbl-medical_encounters)|[圖 15](#fig-15)|
|病房區段|[`ward_segments`](#tbl-ward_segments)|[圖 15](#fig-15)|
|請求項目與住院|[`item_stays`](#tbl-item_stays)|[圖 15](#fig-15)|
|診斷|[`diagnoses`](#tbl-diagnoses)|[圖 15](#fig-15)|
|診斷憑據|[`diagnosis_evidence`](#tbl-diagnosis_evidence)|[圖 15](#fig-15)|
|診斷版本|[`diagnosis_versions`](#tbl-diagnosis_versions)|[圖 15](#fig-15)|
|診斷版本來源|[`diagnosis_sources`](#tbl-diagnosis_sources)|[圖 15](#fig-15)|
|手術及處置|[`procedures`](#tbl-procedures)|[圖 15](#fig-15)|
|臨床評估|[`assessments`](#tbl-assessments)|[圖 15](#fig-15)|
|量表指標|[`assessment_metrics`](#tbl-assessment_metrics)|[圖 15](#fig-15)|
|量測結果|[`assessment_results`](#tbl-assessment_results)|[圖 15](#fig-15)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|事故關係人|[`incident_parties`](#tbl-incident_parties)|[圖 9](#fig-9)|
|理賠請求項目|[`submission_items`](#tbl-submission_items)|[圖 8](#fig-8)|

<a id="fig-16"></a>

### 16　收據與費用歸屬

逐行追查就醫及住院區段，核對費用拆分。 [查閱欄位](#dict-16)

```mermaid
erDiagram
  direction TB
  incident_parties["incident_parties　事故關係人"]
  medical_encounters["medical_encounters　就醫紀錄"]
  submission_items["submission_items　理賠請求項目"]
  medical_receipts["medical_receipts　醫療收據"] {
    text receipt_ref PK "憑證鍵"
    uuid incident_party_id FK "事故鍵"
    text currency_code "收據幣別"
    bigint lock_version "更新鎖版次"
  }
  receipt_lines["receipt_lines　收據明細"] {
    text receipt_ref PK, FK "憑證鍵"
    integer line_no PK "原件行號"
    text reported_care_code "原件就醫分類"
    text expense_code "費用碼"
    numeric self_paid "實付額"
    bigint lock_version "更新鎖版次"
  }
  receipt_line_encounters["receipt_line_encounters　收據明細與就醫"] {
    text receipt_ref PK, FK "收據鍵"
    integer line_no PK, FK "原件行號"
    uuid encounter_id PK, FK "就醫鍵"
  }
  item_receipt_lines["item_receipt_lines　請求項目與收據明細"] {
    uuid item_id PK, FK "理賠請求項目鍵"
    text receipt_ref PK, FK "憑證鍵"
    integer line_no PK, FK "原件行號"
  }
  expense_splits["expense_splits　費用分攤"] {
    text receipt_ref PK, FK "原收據鍵"
    integer line_no PK, FK "行號"
    uuid encounter_id PK, FK "就醫鍵"
    numeric amount "原幣金額"
  }
  incident_parties ||..o{ medical_receipts : "事故鍵"
  medical_receipts ||--o{ receipt_lines : "憑證鍵"
  medical_encounters ||--o{ receipt_line_encounters : "就醫鍵"
  receipt_lines ||--o{ receipt_line_encounters : "收據明細複合鍵"
  submission_items ||--o{ item_receipt_lines : "理賠請求項目鍵"
  receipt_lines ||--o{ item_receipt_lines : "收據明細複合鍵"
  receipt_line_encounters ||--o| expense_splits : "收據明細與就醫複合鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|醫療收據|[`medical_receipts`](#tbl-medical_receipts)|[圖 16](#fig-16)|
|收據明細|[`receipt_lines`](#tbl-receipt_lines)|[圖 16](#fig-16)|
|收據明細與就醫|[`receipt_line_encounters`](#tbl-receipt_line_encounters)|[圖 16](#fig-16)|
|請求項目與收據明細|[`item_receipt_lines`](#tbl-item_receipt_lines)|[圖 16](#fig-16)|
|費用分攤|[`expense_splits`](#tbl-expense_splits)|[圖 16](#fig-16)|
|事故關係人|[`incident_parties`](#tbl-incident_parties)|[圖 9](#fig-9)|
|就醫紀錄|[`medical_encounters`](#tbl-medical_encounters)|[圖 15](#fig-15)|
|理賠請求項目|[`submission_items`](#tbl-submission_items)|[圖 8](#fig-8)|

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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|損失|[`losses`](#tbl-losses)|[圖 17](#fig-17)|
|請求項目與損失|[`item_losses`](#tbl-item_losses)|[圖 17](#fig-17)|
|審理單元與損失|[`review_unit_losses`](#tbl-review_unit_losses)|[圖 17](#fig-17)|
|定損憑據|[`loss_assessment_evidence`](#tbl-loss_assessment_evidence)|[圖 17](#fig-17)|
|賠償責任分攤|[`liability_shares`](#tbl-liability_shares)|[圖 17](#fig-17)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|核定損失|[`decision_losses`](#tbl-decision_losses)|[圖 22](#fig-22)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|事故關係人|[`incident_parties`](#tbl-incident_parties)|[圖 9](#fig-9)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|
|實體財物|[`risk_objects`](#tbl-risk_objects)|[圖 3](#fig-3)|
|理賠請求項目|[`submission_items`](#tbl-submission_items)|[圖 8](#fig-8)|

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
    text reason "說明判斷變更或比較理由"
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
  assessments ||--o{ assessment_observations : "原量測紀錄"
  assessment_results ||--o{ assessment_observations : "量測結果複合鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|給付要件認定標的|[`assessment_cases`](#tbl-assessment_cases)|[圖 18](#fig-18)|
|保險給付要件認定|[`benefit_eligibility_assessments`](#tbl-benefit_eligibility_assessments)|[圖 18](#fig-18)|
|認定前後關係|[`assessment_relations`](#tbl-assessment_relations)|[圖 18](#fig-18)|
|給付要件認定憑據|[`assessment_evidence`](#tbl-assessment_evidence)|[圖 18](#fig-18)|
|採信診斷|[`assessment_diagnoses`](#tbl-assessment_diagnoses)|[圖 18](#fig-18)|
|採信手術|[`assessment_procedures`](#tbl-assessment_procedures)|[圖 18](#fig-18)|
|採信量測|[`assessment_observations`](#tbl-assessment_observations)|[圖 18](#fig-18)|
|量測結果|[`assessment_results`](#tbl-assessment_results)|[圖 15](#fig-15)|
|臨床評估|[`assessments`](#tbl-assessments)|[圖 15](#fig-15)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|診斷版本|[`diagnosis_versions`](#tbl-diagnosis_versions)|[圖 15](#fig-15)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|手術及處置|[`procedures`](#tbl-procedures)|[圖 15](#fig-15)|

<a id="fig-19"></a>

### 19　理算基準與採信

由理算查回本次與歷史認定、適用日、事故版本及團險依據。 [查閱欄位](#dict-19)

```mermaid
erDiagram
  direction TB
  benefit_eligibility_assessments["benefit_eligibility_assessments　保險給付要件認定"]
  calculation_rule_versions["calculation_rule_versions　理算規則版本"]
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  group_enrollments["group_enrollments　團險加退保"]
  identity_reviews["identity_reviews　身分查證結果"]
  incident_revisions["incident_revisions　事故版本"]
  party_assignments["party_assignments　任職及成員歸屬"]
  policy_coverages["policy_coverages　承保項目"]
  claim_calculations["claim_calculations　理賠理算"] {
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
  run_terms["run_terms　修改條款判斷"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid modifier_id PK, FK "條款鍵"
    text result_code "結論"
    text reason "取捨原因"
  }
  run_group_basis["run_group_basis　團險理算依據"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid assignment_id FK "任職版本鍵"
    uuid enrollment_id FK "加保版本鍵"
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
  claim_calculations ||--o{ run_terms : "理算版本鍵"
  policy_coverages ||--o{ run_terms : "條款鍵"
  claim_calculations ||--o| run_group_basis : "理算版本鍵"
  party_assignments ||..o{ run_group_basis : "任職版本鍵"
  group_enrollments ||..o{ run_group_basis : "加保版本鍵"
  claim_calculations ||--o{ run_identities : "理算版本鍵"
  identity_reviews ||--o{ run_identities : "身分查證結果複合鍵"
  claim_calculations ||--o{ run_incidents : "理算版本鍵"
  incident_revisions ||--o{ run_incidents : "事件認定鍵"
  claim_calculations ||--o{ run_evidence : "理算版本鍵"
  evidence_records ||--o{ run_evidence : "來源憑據鍵"
  claim_calculations ||--o{ run_assessments : "理算版本鍵"
  benefit_eligibility_assessments ||--o{ run_assessments : "固定理算實際採用的認定"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|理賠理算|[`claim_calculations`](#tbl-claim_calculations)|[圖 19](#fig-19)|
|理算基準日|[`run_basis_dates`](#tbl-run_basis_dates)|[圖 19](#fig-19)|
|修改條款判斷|[`run_terms`](#tbl-run_terms)|[圖 19](#fig-19)|
|團險理算依據|[`run_group_basis`](#tbl-run_group_basis)|[圖 19](#fig-19)|
|理算採用身分查證|[`run_identities`](#tbl-run_identities)|[圖 19](#fig-19)|
|理算採用事故|[`run_incidents`](#tbl-run_incidents)|[圖 19](#fig-19)|
|理算憑據|[`run_evidence`](#tbl-run_evidence)|[圖 19](#fig-19)|
|理算採信認定|[`run_assessments`](#tbl-run_assessments)|[圖 19](#fig-19)|
|保險給付要件認定|[`benefit_eligibility_assessments`](#tbl-benefit_eligibility_assessments)|[圖 18](#fig-18)|
|理算規則版本|[`calculation_rule_versions`](#tbl-calculation_rule_versions)|[圖 6](#fig-6)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|團險加退保|[`group_enrollments`](#tbl-group_enrollments)|[圖 5](#fig-5)|
|身分查證結果|[`identity_reviews`](#tbl-identity_reviews)|[圖 2](#fig-2)|
|事故版本|[`incident_revisions`](#tbl-incident_revisions)|[圖 9](#fig-9)|
|任職及成員歸屬|[`party_assignments`](#tbl-party_assignments)|[圖 1](#fig-1)|
|承保項目|[`policy_coverages`](#tbl-policy_coverages)|[圖 4](#fig-4)|

<a id="fig-20"></a>

### 20　理算與前項給付

由理算明細查回其他給付的封存決定，核對扣抵與限額。 [查閱欄位](#dict-20)

```mermaid
erDiagram
  direction TB
  claim_calculations["claim_calculations　理賠理算"]
  decision_seals["decision_seals　理賠決定封存"]
  evidence_records["evidence_records　來源憑據"]
  expense_splits["expense_splits　費用分攤"]
  limit_accounts["limit_accounts　限額帳戶"]
  limit_programs["limit_programs　限額制度"]
  run_evidence["run_evidence　理算憑據"]
  calculation_inputs["calculation_inputs　理算輸入"] {
    uuid run_id PK, FK "理算版本鍵"
    text input_code PK "輸入項目"
    integer item_no PK "同項次序"
    numeric number_value "數值"
    text code_value "類別值"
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
    text reason "修正理由"
    text actor_ref "經辦人"
  }
  run_expenses["run_expenses　理算認列費用"] {
    uuid run_id PK, FK "理算版本鍵"
    text receipt_ref PK, FK "收據鍵"
    integer line_no PK, FK "行號"
    uuid encounter_id PK, FK "就醫鍵"
    numeric recognized "認列原幣"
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
  expense_splits ||--o{ run_expenses : "費用分攤複合鍵"
  claim_calculations ||--o{ benefit_eligibility_periods : "理算版本鍵"
  claim_calculations ||--o{ run_limits : "理算版本鍵"
  limit_accounts ||--o{ run_limits : "帳戶鍵"
  claim_calculations ||--o{ limit_bases : "理算版本鍵"
  limit_programs ||--o{ limit_bases : "適用限額計畫"
  evidence_records ||--o{ limit_bases : "來源憑據鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|理算輸入|[`calculation_inputs`](#tbl-calculation_inputs)|[圖 20](#fig-20)|
|理算輸入憑據|[`input_evidence`](#tbl-input_evidence)|[圖 20](#fig-20)|
|理算明細|[`calculation_items`](#tbl-calculation_items)|[圖 20](#fig-20)|
|理算引用的其他項目核定|[`calculation_prior_awards`](#tbl-calculation_prior_awards)|[圖 20](#fig-20)|
|理算調整|[`calculation_adjustments`](#tbl-calculation_adjustments)|[圖 20](#fig-20)|
|理算認列費用|[`run_expenses`](#tbl-run_expenses)|[圖 20](#fig-20)|
|持續給付資格期間|[`benefit_eligibility_periods`](#tbl-benefit_eligibility_periods)|[圖 20](#fig-20)|
|理算限額用量|[`run_limits`](#tbl-run_limits)|[圖 20](#fig-20)|
|限額分攤依據|[`limit_bases`](#tbl-limit_bases)|[圖 20](#fig-20)|
|理賠理算|[`claim_calculations`](#tbl-claim_calculations)|[圖 19](#fig-19)|
|理賠決定封存|[`decision_seals`](#tbl-decision_seals)|[圖 22](#fig-22)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|費用分攤|[`expense_splits`](#tbl-expense_splits)|[圖 16](#fig-16)|
|限額帳戶|[`limit_accounts`](#tbl-limit_accounts)|[圖 7](#fig-7)|
|限額制度|[`limit_programs`](#tbl-limit_programs)|[圖 7](#fig-7)|
|理算憑據|[`run_evidence`](#tbl-run_evidence)|[圖 19](#fig-19)|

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
    text reason "說明例外、取代或排除原因"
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
    uuid evidence_id FK "來源憑據鍵"
  }
  decision_exceptions["decision_exceptions　例外核准"] {
    uuid run_id PK, FK "理算版本鍵"
    text approved_code "經例外授權的最終決定"
    text authority_ref "回查核准人與權限"
    text reason "說明例外、取代或排除原因"
    uuid evidence_id FK "來源憑據鍵"
  }
  policy_claims ||--o{ review_candidates : "所屬案件"
  procedures ||--o{ review_candidates : "待審手術"
  evidence_records ||..o{ review_candidates : "來源憑據鍵"
  coverage_benefits ||--o{ review_candidates : "保險給付項目複合鍵"
  policy_claims ||--o{ candidate_results : "候選手術所屬案件"
  procedures ||--o{ candidate_results : "定位原手術紀錄"
  claim_review_units |o..o{ candidate_results : "審理單元鍵"
  review_candidates ||--o{ candidate_results : "候選手術複合鍵"
  claim_calculations ||--o{ run_reviews : "理算版本鍵"
  claim_calculations ||--o| rule_conclusions : "理算版本鍵"
  evidence_records ||..o{ rule_conclusions : "來源憑據鍵"
  rule_conclusions ||--o| decision_exceptions : "理算版本鍵"
  evidence_records ||..o{ decision_exceptions : "來源憑據鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|候選手術|[`review_candidates`](#tbl-review_candidates)|[圖 21](#fig-21)|
|候選手術處理結果|[`candidate_results`](#tbl-candidate_results)|[圖 21](#fig-21)|
|理算覆核|[`run_reviews`](#tbl-run_reviews)|[圖 21](#fig-21)|
|規則建議結果|[`rule_conclusions`](#tbl-rule_conclusions)|[圖 21](#fig-21)|
|例外核准|[`decision_exceptions`](#tbl-decision_exceptions)|[圖 21](#fig-21)|
|理賠理算|[`claim_calculations`](#tbl-claim_calculations)|[圖 19](#fig-19)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|保險給付項目|[`coverage_benefits`](#tbl-coverage_benefits)|[圖 4](#fig-4)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|理賠案件|[`policy_claims`](#tbl-policy_claims)|[圖 8](#fig-8)|
|手術及處置|[`procedures`](#tbl-procedures)|[圖 15](#fig-15)|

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
  incident_causes["incident_causes　事故原因"]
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
    text reason "裁定理由"
    text reviewer_ref "核定人"
  }
  decision_evidence["decision_evidence　理賠決定憑據"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
    text weight_code "採信結果"
    text reason "取捨原因"
  }
  decision_deaths["decision_deaths　核賠採用身故查證"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid incident_party_id FK "身故當事人"
    timestamptz checked_at FK "查證時點"
  }
  decision_causes["decision_causes　核賠採用事故原因"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid incident_id PK, FK "事件鍵"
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
  incident_causes ||--o{ decision_causes : "事故原因複合鍵"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|理賠決定|[`claim_decisions`](#tbl-claim_decisions)|[圖 22](#fig-22)|
|理賠決定憑據|[`decision_evidence`](#tbl-decision_evidence)|[圖 22](#fig-22)|
|核賠採用身故查證|[`decision_deaths`](#tbl-decision_deaths)|[圖 22](#fig-22)|
|核賠採用事故原因|[`decision_causes`](#tbl-decision_causes)|[圖 22](#fig-22)|
|核賠採用失能與長照認定|[`decision_findings`](#tbl-decision_findings)|[圖 22](#fig-22)|
|核賠採用生存查證|[`decision_survival`](#tbl-decision_survival)|[圖 22](#fig-22)|
|核定損失|[`decision_losses`](#tbl-decision_losses)|[圖 22](#fig-22)|
|理賠決定封存|[`decision_seals`](#tbl-decision_seals)|[圖 22](#fig-22)|
|理賠決定通知|[`decision_notices`](#tbl-decision_notices)|[圖 22](#fig-22)|
|限額異動|[`limit_movements`](#tbl-limit_movements)|[圖 22](#fig-22)|
|理賠理算|[`claim_calculations`](#tbl-claim_calculations)|[圖 19](#fig-19)|
|身故查證|[`death_findings`](#tbl-death_findings)|[圖 14](#fig-14)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|失能及長照認定|[`functional_findings`](#tbl-functional_findings)|[圖 14](#fig-14)|
|事故原因|[`incident_causes`](#tbl-incident_causes)|[圖 9](#fig-9)|
|限額帳戶|[`limit_accounts`](#tbl-limit_accounts)|[圖 7](#fig-7)|
|損失|[`losses`](#tbl-losses)|[圖 17](#fig-17)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|
|生存查證|[`survival_checks`](#tbl-survival_checks)|[圖 14](#fig-14)|

<a id="fig-23"></a>

### 23　給付權利與義務

由給付義務追查每版權利與不同給付方式。 [查閱欄位](#dict-23)

```mermaid
erDiagram
  direction TB
  claim_decisions["claim_decisions　理賠決定"]
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  beneficiary_findings["beneficiary_findings　給付權利人認定"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid beneficiary_id PK, FK "候選權利人"
    text basis_code "取得權利依據"
    text result_code "權利結論"
    numeric right_amount "本版現金權利本金"
  }
  beneficiary_finding_evidence["beneficiary_finding_evidence　給付權利認定憑據"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid beneficiary_id PK, FK "候選權利人"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  benefit_obligations["benefit_obligations　保險給付義務"] {
    uuid obligation_id PK "給付義務鍵"
    uuid review_unit_id FK, UK "審理單元鍵"
    text obligation_ref UK "審理單元內穩定的業務識別"
  }
  period_rights["period_rights　各版給付權利"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid beneficiary_id PK, FK "核對各受益人的權利份額"
    uuid obligation_id PK, FK "給付義務鍵"
    numeric amount "本筆理賠幣金額，用於逐筆平衡"
  }
  awarded_benefits["awarded_benefits　核定給付內容"] {
    uuid benefit_id PK "給付鍵"
    uuid decision_id FK, UK "理賠決定鍵"
    text benefit_kind UK "履行方式"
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
  claim_decisions ||--o{ beneficiary_findings : "理賠決定鍵"
  parties ||--o{ beneficiary_findings : "候選權利人"
  evidence_records ||--o{ beneficiary_finding_evidence : "來源憑據鍵"
  beneficiary_findings ||--o{ beneficiary_finding_evidence : "給付權利人認定複合鍵"
  claim_review_units ||..o{ benefit_obligations : "審理單元鍵"
  benefit_obligations ||--o{ period_rights : "給付義務鍵"
  claim_decisions ||--o{ period_rights : "理賠決定鍵"
  parties ||--o{ period_rights : "核對各受益人的權利份額"
  beneficiary_findings ||--o{ period_rights : "給付權利人認定複合鍵"
  claim_decisions ||..o{ awarded_benefits : "理賠決定鍵"
  awarded_benefits ||--o{ premium_waivers : "給付鍵"
  evidence_records ||..o{ waiver_events : "來源憑據鍵"
  premium_waivers ||--o{ waiver_events : "保費豁免複合鍵"
  claim_decisions ||..o{ fund_redemptions : "理賠決定鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|給付權利人認定|[`beneficiary_findings`](#tbl-beneficiary_findings)|[圖 23](#fig-23)|
|給付權利認定憑據|[`beneficiary_finding_evidence`](#tbl-beneficiary_finding_evidence)|[圖 23](#fig-23)|
|保險給付義務|[`benefit_obligations`](#tbl-benefit_obligations)|[圖 23](#fig-23)|
|各版給付權利|[`period_rights`](#tbl-period_rights)|[圖 23](#fig-23)|
|核定給付內容|[`awarded_benefits`](#tbl-awarded_benefits)|[圖 23](#fig-23)|
|保費豁免|[`premium_waivers`](#tbl-premium_waivers)|[圖 23](#fig-23)|
|豁免狀態異動|[`waiver_events`](#tbl-waiver_events)|[圖 23](#fig-23)|
|基金贖回|[`fund_redemptions`](#tbl-fund_redemptions)|[圖 23](#fig-23)|
|理賠決定|[`claim_decisions`](#tbl-claim_decisions)|[圖 22](#fig-22)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|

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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|保險給付期次|[`benefit_installments`](#tbl-benefit_installments)|[圖 24](#fig-24)|
|期次生存查證|[`installment_survival`](#tbl-installment_survival)|[圖 24](#fig-24)|
|期次失能與長照認定|[`installment_findings`](#tbl-installment_findings)|[圖 24](#fig-24)|
|期次付款管制|[`installment_events`](#tbl-installment_events)|[圖 24](#fig-24)|
|給付權利人分配明細|[`benefit_allocations`](#tbl-benefit_allocations)|[圖 24](#fig-24)|
|給付結算調整|[`settlement_adjustments`](#tbl-settlement_adjustments)|[圖 24](#fig-24)|
|核定給付內容|[`awarded_benefits`](#tbl-awarded_benefits)|[圖 23](#fig-23)|
|保險給付義務|[`benefit_obligations`](#tbl-benefit_obligations)|[圖 23](#fig-23)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|失能及長照認定|[`functional_findings`](#tbl-functional_findings)|[圖 14](#fig-14)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|
|生存查證|[`survival_checks`](#tbl-survival_checks)|[圖 14](#fig-14)|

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
    text reason "調整或否決時必填"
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

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|遲延利息理算|[`late_interest_calculations`](#tbl-late_interest_calculations)|[圖 25](#fig-25)|
|停計期間|[`interest_suspensions`](#tbl-interest_suspensions)|[圖 25](#fig-25)|
|計息區段|[`interest_segments`](#tbl-interest_segments)|[圖 25](#fig-25)|
|遲延利息核定|[`late_interest_decisions`](#tbl-late_interest_decisions)|[圖 25](#fig-25)|
|給付權利人分配明細|[`benefit_allocations`](#tbl-benefit_allocations)|[圖 24](#fig-24)|
|理賠期限|[`claim_deadlines`](#tbl-claim_deadlines)|[圖 12](#fig-12)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|結算調整授權|[`settlement_authorizations`](#tbl-settlement_authorizations)|[圖 26](#fig-26)|

<a id="fig-26"></a>

### 26　付款與退匯

從指示行追到實付、退匯及利息返還。 [查閱欄位](#dict-26)

```mermaid
erDiagram
  direction TB
  benefit_allocations["benefit_allocations　給付權利人分配明細"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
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
    uuid payee_id FK "指定收款人"
    text currency_code "指令幣別"
    numeric requested_amount "指令金額"
  }
  instruction_lines["instruction_lines　付款指示明細"] {
    uuid instruction_id PK, FK "指令鍵"
    uuid allocation_id PK, FK "權利人分配鍵"
    numeric reserved_amount "理賠幣占用額"
    numeric interest_amount "預占中的利息部分"
  }
  payment_events["payment_events　付款狀態異動"] {
    uuid instruction_id PK, FK "管理對象"
    integer event_no PK "事件序號"
    text state_code "轉入狀態"
    timestamptz occurred_at "發生時間"
    text actor_ref "執行者"
    text reason "原因"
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
    text reason "原因"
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
  parties ||..o{ payment_instructions : "指定收款人"
  payment_instructions ||--o{ instruction_lines : "指令鍵"
  benefit_allocations ||--o{ instruction_lines : "權利人分配鍵"
  payment_instructions ||--o{ payment_events : "管理對象"
  payment_instructions ||..o| payouts : "支付指令"
  parties ||..o{ payouts : "實收人"
  payouts ||--o{ payout_lines : "支付鍵"
  benefit_allocations ||--o{ payout_lines : "權利人分配鍵"
  payouts ||--o| payout_reversals : "原支付鍵"
  benefit_allocations ||..o{ interest_returns : "權利人分配鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|結算調整授權|[`settlement_authorizations`](#tbl-settlement_authorizations)|[圖 26](#fig-26)|
|匯率確認|[`fx_confirmations`](#tbl-fx_confirmations)|[圖 26](#fig-26)|
|付款指示|[`payment_instructions`](#tbl-payment_instructions)|[圖 26](#fig-26)|
|付款指示明細|[`instruction_lines`](#tbl-instruction_lines)|[圖 26](#fig-26)|
|付款狀態異動|[`payment_events`](#tbl-payment_events)|[圖 26](#fig-26)|
|實際付款|[`payouts`](#tbl-payouts)|[圖 26](#fig-26)|
|實付明細|[`payout_lines`](#tbl-payout_lines)|[圖 26](#fig-26)|
|付款沖正|[`payout_reversals`](#tbl-payout_reversals)|[圖 26](#fig-26)|
|溢付利息收回|[`interest_returns`](#tbl-interest_returns)|[圖 26](#fig-26)|
|給付權利人分配明細|[`benefit_allocations`](#tbl-benefit_allocations)|[圖 24](#fig-24)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|

<a id="fig-27"></a>

### 27　追收與抵銷

核對改判後的追收來源、授權及實收分攤。 [查閱欄位](#dict-27)

```mermaid
erDiagram
  direction TB
  benefit_allocations["benefit_allocations　給付權利人分配明細"]
  claim_decisions["claim_decisions　理賠決定"]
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
    uuid decision_id FK "理賠決定鍵"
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
    uuid decision_id FK "理賠決定鍵"
  }
  collection_authorities["collection_authorities　代領授權"] {
    uuid instruction_id PK, FK "指令鍵"
    uuid allocation_id PK, FK "權利人分配鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  recovery_releases["recovery_releases　追收沖銷"] {
    uuid decision_id PK, FK "理賠決定鍵"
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
  claim_decisions ||..o{ decision_recoveries : "理賠決定鍵"
  claim_recoveries ||--o{ recovery_sources : "應收鍵"
  payout_lines ||--o{ recovery_sources : "實付明細複合鍵"
  claim_decisions ||..o{ decision_offsets : "理賠決定鍵"
  settlement_adjustments ||--o| decision_offsets : "給付結算調整複合鍵"
  evidence_records ||--o{ collection_authorities : "來源憑據鍵"
  instruction_lines ||--o{ collection_authorities : "付款指示明細複合鍵"
  claim_decisions ||--o{ recovery_releases : "理賠決定鍵"
  claim_recoveries ||--o{ recovery_releases : "原追收"
  benefit_allocations ||--o{ recovery_releases : "權利人分配鍵"
  recovery_sources ||--o{ recovery_releases : "追收來源複合鍵"
  claim_recoveries ||..o{ recovery_receipts : "理賠回收鍵"
  recovery_receipts ||--o{ recovery_applications : "定位實收款及其追收債權"
  payout_lines ||--o{ recovery_applications : "實付明細複合鍵"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|理賠回收|[`claim_recoveries`](#tbl-claim_recoveries)|[圖 27](#fig-27)|
|改判追收|[`decision_recoveries`](#tbl-decision_recoveries)|[圖 27](#fig-27)|
|追收來源|[`recovery_sources`](#tbl-recovery_sources)|[圖 27](#fig-27)|
|改判沖減|[`decision_offsets`](#tbl-decision_offsets)|[圖 27](#fig-27)|
|代領授權|[`collection_authorities`](#tbl-collection_authorities)|[圖 27](#fig-27)|
|追收沖銷|[`recovery_releases`](#tbl-recovery_releases)|[圖 27](#fig-27)|
|理賠回收款實收|[`recovery_receipts`](#tbl-recovery_receipts)|[圖 27](#fig-27)|
|回收款分攤|[`recovery_applications`](#tbl-recovery_applications)|[圖 27](#fig-27)|
|給付權利人分配明細|[`benefit_allocations`](#tbl-benefit_allocations)|[圖 24](#fig-24)|
|理賠決定|[`claim_decisions`](#tbl-claim_decisions)|[圖 22](#fig-22)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|
|付款指示明細|[`instruction_lines`](#tbl-instruction_lines)|[圖 26](#fig-26)|
|主體|[`parties`](#tbl-parties)|[圖 1](#fig-1)|
|實付明細|[`payout_lines`](#tbl-payout_lines)|[圖 26](#fig-26)|
|給付結算調整|[`settlement_adjustments`](#tbl-settlement_adjustments)|[圖 24](#fig-24)|

<a id="fig-28"></a>

### 28　會計與結案後複查

核對分錄及爭議審查結果，必要時回到原單元重審。 [查閱欄位](#dict-28)

```mermaid
erDiagram
  direction TB
  claim_decisions["claim_decisions　理賠決定"]
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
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
    text result_code "結果"
    uuid replacement_id FK "履行申覆的新核定"
  }
  journal_entries ||--o{ journal_lines : "傳票鍵"
  claim_review_units ||..o{ review_cases : "審理單元鍵"
  review_cases ||--o{ review_evidence : "作業鍵"
  evidence_records ||--o{ review_evidence : "來源憑據鍵"
  review_cases ||--o| review_decisions : "審查鍵"
  claim_decisions ||..o{ review_decisions : "理賠決定鍵"
  review_cases ||--o| review_outcomes : "作業鍵"
  claim_decisions |o..o{ review_outcomes : "履行申覆的新核定"
```

|中文名稱|資料表|完整欄位圖|
|---|---|---|
|會計分錄|[`journal_entries`](#tbl-journal_entries)|[圖 28](#fig-28)|
|分錄明細|[`journal_lines`](#tbl-journal_lines)|[圖 28](#fig-28)|
|審查事項|[`review_cases`](#tbl-review_cases)|[圖 28](#fig-28)|
|審查憑據|[`review_evidence`](#tbl-review_evidence)|[圖 28](#fig-28)|
|審查所涉原決定|[`review_decisions`](#tbl-review_decisions)|[圖 28](#fig-28)|
|審查結論|[`review_outcomes`](#tbl-review_outcomes)|[圖 28](#fig-28)|
|理賠決定|[`claim_decisions`](#tbl-claim_decisions)|[圖 22](#fig-22)|
|理賠審理單元|[`claim_review_units`](#tbl-claim_review_units)|[圖 10](#fig-10)|
|來源憑據|[`evidence_records`](#tbl-evidence_records)|[圖 2](#fig-2)|

<a id="dictionary"></a>
<a id="fields"></a>

## 3. 欄位字典

<a id="table-index"></a>

### 英文與繁體中文表名對照

依業務流程排列。點選英文表名可查閱欄位定義。

|英文表名|繁體中文名稱|關係圖|正規化|
|---|---|---|---|
|[`parties`](#tbl-parties)|主體|[圖 1](#fig-1)|[3NF](#nf-1)|
|[`persons`](#tbl-persons)|自然人|[圖 1](#fig-1)|[3NF](#nf-1)|
|[`party_identifiers`](#tbl-party_identifiers)|主體識別資料|[圖 1](#fig-1)|[3NF](#nf-1)|
|[`organizations`](#tbl-organizations)|組織|[圖 1](#fig-1)|[3NF](#nf-1)|
|[`organization_units`](#tbl-organization_units)|組織單位|[圖 1](#fig-1)|[3NF](#nf-1)|
|[`unit_names`](#tbl-unit_names)|單位名稱|[圖 1](#fig-1)|[3NF](#nf-1)|
|[`organization_unit_relations`](#tbl-organization_unit_relations)|單位關聯|[圖 1](#fig-1)|[3NF](#nf-1)|
|[`party_roles`](#tbl-party_roles)|組織角色|[圖 1](#fig-1)|[3NF](#nf-1)|
|[`party_assignments`](#tbl-party_assignments)|任職及成員歸屬|[圖 1](#fig-1)|[3NF](#nf-1)|
|[`evidence_sources`](#tbl-evidence_sources)|憑據來源|[圖 2](#fig-2)|[3NF](#nf-2)|
|[`evidence_types`](#tbl-evidence_types)|憑據類別|[圖 2](#fig-2)|[3NF](#nf-2)|
|[`evidence_records`](#tbl-evidence_records)|來源憑據|[圖 2](#fig-2)|[3NF](#nf-2)|
|[`identity_evidence`](#tbl-identity_evidence)|待查證身分記載|[圖 2](#fig-2)|[3NF](#nf-2)|
|[`identity_reviews`](#tbl-identity_reviews)|身分查證結果|[圖 2](#fig-2)|[3NF](#nf-2)|
|[`identity_review_evidence`](#tbl-identity_review_evidence)|身分查證憑據|[圖 2](#fig-2)|[3NF](#nf-2)|
|[`policy_versions`](#tbl-policy_versions)|保險契約版本|[圖 3](#fig-3)|[3NF](#nf-3)|
|[`policy_roles`](#tbl-policy_roles)|保險契約關係人|[圖 3](#fig-3)|[3NF](#nf-3)|
|[`risk_objects`](#tbl-risk_objects)|實體財物|[圖 3](#fig-3)|[3NF](#nf-3)|
|[`insured_subjects`](#tbl-insured_subjects)|保險標的|[圖 3](#fig-3)|[3NF](#nf-3)|
|[`subject_parties`](#tbl-subject_parties)|主體標的|[圖 3](#fig-3)|[3NF](#nf-3)|
|[`subject_properties`](#tbl-subject_properties)|財物標的|[圖 3](#fig-3)|[3NF](#nf-3)|
|[`subject_liabilities`](#tbl-subject_liabilities)|法律責任標的|[圖 3](#fig-3)|[3NF](#nf-3)|
|[`subject_interests`](#tbl-subject_interests)|經濟利益標的|[圖 3](#fig-3)|[3NF](#nf-3)|
|[`subject_groups`](#tbl-subject_groups)|群體標的|[圖 3](#fig-3)|[3NF](#nf-3)|
|[`policy_coverages`](#tbl-policy_coverages)|承保項目|[圖 4](#fig-4)|[3NF](#nf-4)|
|[`coverage_subjects`](#tbl-coverage_subjects)|承保對象|[圖 4](#fig-4)|[3NF](#nf-4)|
|[`coverage_relations`](#tbl-coverage_relations)|承保項目關聯|[圖 4](#fig-4)|[3NF](#nf-4)|
|[`coverage_effectivity`](#tbl-coverage_effectivity)|承保效力異動|[圖 4](#fig-4)|[3NF](#nf-4)|
|[`benefit_types`](#tbl-benefit_types)|給付種類|[圖 4](#fig-4)|[3NF](#nf-4)|
|[`coverage_benefits`](#tbl-coverage_benefits)|保險給付項目|[圖 4](#fig-4)|[3NF](#nf-4)|
|[`benefit_term_applications`](#tbl-benefit_term_applications)|給付條款適用|[圖 4](#fig-4)|[3NF](#nf-4)|
|[`benefit_subjects`](#tbl-benefit_subjects)|給付適用對象|[圖 4](#fig-4)|[3NF](#nf-4)|
|[`group_coverage_units`](#tbl-group_coverage_units)|團險承保單位|[圖 5](#fig-5)|[3NF](#nf-5)|
|[`group_enrollments`](#tbl-group_enrollments)|團險加退保|[圖 5](#fig-5)|[3NF](#nf-5)|
|[`enrollment_evidence`](#tbl-enrollment_evidence)|加退保憑據|[圖 5](#fig-5)|[3NF](#nf-5)|
|[`group_exclusions`](#tbl-group_exclusions)|團險資格排除|[圖 5](#fig-5)|[3NF](#nf-5)|
|[`plan_benefits`](#tbl-plan_benefits)|團險方案給付|[圖 5](#fig-5)|[3NF](#nf-5)|
|[`calculation_rule_versions`](#tbl-calculation_rule_versions)|理算規則版本|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`benefit_rules`](#tbl-benefit_rules)|保險給付規則|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`rule_modifiers`](#tbl-rule_modifiers)|規則包修改條款|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`benefit_criteria`](#tbl-benefit_criteria)|給付要件|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`criterion_outcomes`](#tbl-criterion_outcomes)|判準允許結果|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`benefit_coordination_rules`](#tbl-benefit_coordination_rules)|給付項目協調規則|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`benefit_dependencies`](#tbl-benefit_dependencies)|給付項目間的扣抵與互斥|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`benefit_deadline_rules`](#tbl-benefit_deadline_rules)|給付期限規則|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`required_reviews`](#tbl-required_reviews)|必要覆核|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`expense_caps`](#tbl-expense_caps)|純實支給付項目|[圖 6](#fig-6)|[3NF](#nf-6)|
|[`limit_programs`](#tbl-limit_programs)|限額制度|[圖 7](#fig-7)|[3NF](#nf-7)|
|[`limit_scopes`](#tbl-limit_scopes)|限額歸屬範圍|[圖 7](#fig-7)|[3NF](#nf-7)|
|[`limit_accounts`](#tbl-limit_accounts)|限額帳戶|[圖 7](#fig-7)|[3NF](#nf-7)|
|[`coverage_limits`](#tbl-coverage_limits)|給付適用限額|[圖 7](#fig-7)|[3NF](#nf-7)|
|[`claim_submissions`](#tbl-claim_submissions)|理賠申請|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`submission_items`](#tbl-submission_items)|理賠請求項目|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`item_parties`](#tbl-item_parties)|請求項目關係人|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`item_evidence`](#tbl-item_evidence)|請求項目憑據|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`policy_claims`](#tbl-policy_claims)|理賠案件|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`claim_item_assignments`](#tbl-claim_item_assignments)|請求項目分案|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`claim_links`](#tbl-claim_links)|案件關聯|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`claim_identities`](#tbl-claim_identities)|案件採用身分查證|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`claim_targets`](#tbl-claim_targets)|案件比對對象|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`claim_events`](#tbl-claim_events)|案件狀態異動|[圖 8](#fig-8)|[3NF](#nf-8)|
|[`incidents`](#tbl-incidents)|申報事故|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`incident_parties`](#tbl-incident_parties)|事故關係人|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`incident_roles`](#tbl-incident_roles)|事故角色|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`incident_categories`](#tbl-incident_categories)|事故類別|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`incident_causes`](#tbl-incident_causes)|事故原因|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`item_incidents`](#tbl-item_incidents)|請求項目與事故|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`incident_links`](#tbl-incident_links)|事故關聯|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`incident_revisions`](#tbl-incident_revisions)|事故版本|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`revision_causes`](#tbl-revision_causes)|事故版本原因|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`revision_evidence`](#tbl-revision_evidence)|事故版本憑據|[圖 9](#fig-9)|[3NF](#nf-9)|
|[`benefit_occurrences`](#tbl-benefit_occurrences)|給付審理事由|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`claim_review_units`](#tbl-claim_review_units)|理賠審理單元|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`item_review_units`](#tbl-item_review_units)|請求與審理單元|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`review_unit_claimants`](#tbl-review_unit_claimants)|理賠請求人|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`review_unit_incidents`](#tbl-review_unit_incidents)|審理單元與事故|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`affected_parties`](#tbl-affected_parties)|第三人傷者|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`benefit_due_events`](#tbl-benefit_due_events)|到期給付基準|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`claim_unit_assignments`](#tbl-claim_unit_assignments)|案件承辦單位|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`review_unit_events`](#tbl-review_unit_events)|審理單元狀態異動|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`review_unit_scopes`](#tbl-review_unit_scopes)|審理單元限額歸屬|[圖 10](#fig-10)|[3NF](#nf-10)|
|[`coverage_assessments`](#tbl-coverage_assessments)|承保比對結果|[圖 11](#fig-11)|[3NF](#nf-11)|
|[`member_eligibility`](#tbl-member_eligibility)|成員承保資格|[圖 11](#fig-11)|[3NF](#nf-11)|
|[`member_eligibility_evidence`](#tbl-member_eligibility_evidence)|成員資格憑據|[圖 11](#fig-11)|[3NF](#nf-11)|
|[`document_requirements`](#tbl-document_requirements)|理賠應備文件|[圖 12](#fig-12)|[3NF](#nf-12)|
|[`requirement_assessments`](#tbl-requirement_assessments)|文件需求審查|[圖 12](#fig-12)|[3NF](#nf-12)|
|[`requirement_evidence`](#tbl-requirement_evidence)|文件審查憑據|[圖 12](#fig-12)|[3NF](#nf-12)|
|[`completeness_assessments`](#tbl-completeness_assessments)|文件齊備認定|[圖 12](#fig-12)|[3NF](#nf-12)|
|[`claim_deadlines`](#tbl-claim_deadlines)|理賠期限|[圖 12](#fig-12)|[3NF](#nf-12)|
|[`deadline_evidence`](#tbl-deadline_evidence)|期限認定憑據|[圖 12](#fig-12)|[3NF](#nf-12)|
|[`reserve_categories`](#tbl-reserve_categories)|準備金類別|[圖 13](#fig-13)|[3NF](#nf-13)|
|[`claim_reserve_lines`](#tbl-claim_reserve_lines)|個案賠款準備金明細|[圖 13](#fig-13)|[3NF](#nf-13)|
|[`reserve_movements`](#tbl-reserve_movements)|準備金異動|[圖 13](#fig-13)|[3NF](#nf-13)|
|[`reserve_reversals`](#tbl-reserve_reversals)|準備金沖正|[圖 13](#fig-13)|[3NF](#nf-13)|
|[`death_findings`](#tbl-death_findings)|身故查證|[圖 14](#fig-14)|[3NF](#nf-14)|
|[`death_finding_evidence`](#tbl-death_finding_evidence)|身故查證憑據|[圖 14](#fig-14)|[3NF](#nf-14)|
|[`functional_findings`](#tbl-functional_findings)|失能及長照認定|[圖 14](#fig-14)|[3NF](#nf-14)|
|[`functional_finding_evidence`](#tbl-functional_finding_evidence)|失能及長照認定憑據|[圖 14](#fig-14)|[3NF](#nf-14)|
|[`survival_checks`](#tbl-survival_checks)|生存查證|[圖 14](#fig-14)|[3NF](#nf-14)|
|[`survival_check_evidence`](#tbl-survival_check_evidence)|生存查證憑據|[圖 14](#fig-14)|[3NF](#nf-14)|
|[`medical_encounters`](#tbl-medical_encounters)|就醫紀錄|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`ward_segments`](#tbl-ward_segments)|病房區段|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`item_stays`](#tbl-item_stays)|請求項目與住院|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`diagnoses`](#tbl-diagnoses)|診斷|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`diagnosis_evidence`](#tbl-diagnosis_evidence)|診斷憑據|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`diagnosis_versions`](#tbl-diagnosis_versions)|診斷版本|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`diagnosis_sources`](#tbl-diagnosis_sources)|診斷版本來源|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`procedures`](#tbl-procedures)|手術及處置|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`assessments`](#tbl-assessments)|臨床評估|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`assessment_metrics`](#tbl-assessment_metrics)|量表指標|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`assessment_results`](#tbl-assessment_results)|量測結果|[圖 15](#fig-15)|[3NF](#nf-15)|
|[`medical_receipts`](#tbl-medical_receipts)|醫療收據|[圖 16](#fig-16)|[3NF](#nf-16)|
|[`receipt_lines`](#tbl-receipt_lines)|收據明細|[圖 16](#fig-16)|[3NF](#nf-16)|
|[`receipt_line_encounters`](#tbl-receipt_line_encounters)|收據明細與就醫|[圖 16](#fig-16)|[3NF](#nf-16)|
|[`item_receipt_lines`](#tbl-item_receipt_lines)|請求項目與收據明細|[圖 16](#fig-16)|[3NF](#nf-16)|
|[`expense_splits`](#tbl-expense_splits)|費用分攤|[圖 16](#fig-16)|[3NF](#nf-16)|
|[`losses`](#tbl-losses)|損失|[圖 17](#fig-17)|[3NF](#nf-17)|
|[`item_losses`](#tbl-item_losses)|請求項目與損失|[圖 17](#fig-17)|[3NF](#nf-17)|
|[`review_unit_losses`](#tbl-review_unit_losses)|審理單元與損失|[圖 17](#fig-17)|[3NF](#nf-17)|
|[`loss_assessment_evidence`](#tbl-loss_assessment_evidence)|定損憑據|[圖 17](#fig-17)|[3NF](#nf-17)|
|[`liability_shares`](#tbl-liability_shares)|賠償責任分攤|[圖 17](#fig-17)|[3NF](#nf-17)|
|[`assessment_cases`](#tbl-assessment_cases)|給付要件認定標的|[圖 18](#fig-18)|[3NF](#nf-18)|
|[`benefit_eligibility_assessments`](#tbl-benefit_eligibility_assessments)|保險給付要件認定|[圖 18](#fig-18)|[3NF](#nf-18)|
|[`assessment_relations`](#tbl-assessment_relations)|認定前後關係|[圖 18](#fig-18)|[3NF](#nf-18)|
|[`assessment_evidence`](#tbl-assessment_evidence)|給付要件認定憑據|[圖 18](#fig-18)|[3NF](#nf-18)|
|[`assessment_diagnoses`](#tbl-assessment_diagnoses)|採信診斷|[圖 18](#fig-18)|[3NF](#nf-18)|
|[`assessment_procedures`](#tbl-assessment_procedures)|採信手術|[圖 18](#fig-18)|[3NF](#nf-18)|
|[`assessment_observations`](#tbl-assessment_observations)|採信量測|[圖 18](#fig-18)|[3NF](#nf-18)|
|[`claim_calculations`](#tbl-claim_calculations)|理賠理算|[圖 19](#fig-19)|[3NF](#nf-19)|
|[`run_basis_dates`](#tbl-run_basis_dates)|理算基準日|[圖 19](#fig-19)|[3NF](#nf-19)|
|[`run_terms`](#tbl-run_terms)|修改條款判斷|[圖 19](#fig-19)|[3NF](#nf-19)|
|[`run_group_basis`](#tbl-run_group_basis)|團險理算依據|[圖 19](#fig-19)|[3NF](#nf-19)|
|[`run_identities`](#tbl-run_identities)|理算採用身分查證|[圖 19](#fig-19)|[3NF](#nf-19)|
|[`run_incidents`](#tbl-run_incidents)|理算採用事故|[圖 19](#fig-19)|[3NF](#nf-19)|
|[`run_evidence`](#tbl-run_evidence)|理算憑據|[圖 19](#fig-19)|[3NF](#nf-19)|
|[`run_assessments`](#tbl-run_assessments)|理算採信認定|[圖 19](#fig-19)|[3NF](#nf-19)|
|[`calculation_inputs`](#tbl-calculation_inputs)|理算輸入|[圖 20](#fig-20)|[3NF](#nf-20)|
|[`input_evidence`](#tbl-input_evidence)|理算輸入憑據|[圖 20](#fig-20)|[3NF](#nf-20)|
|[`calculation_items`](#tbl-calculation_items)|理算明細|[圖 20](#fig-20)|[3NF](#nf-20)|
|[`calculation_prior_awards`](#tbl-calculation_prior_awards)|理算引用的其他項目核定|[圖 20](#fig-20)|[3NF](#nf-20)|
|[`calculation_adjustments`](#tbl-calculation_adjustments)|理算調整|[圖 20](#fig-20)|[3NF](#nf-20)|
|[`run_expenses`](#tbl-run_expenses)|理算認列費用|[圖 20](#fig-20)|[3NF](#nf-20)|
|[`benefit_eligibility_periods`](#tbl-benefit_eligibility_periods)|持續給付資格期間|[圖 20](#fig-20)|[3NF](#nf-20)|
|[`run_limits`](#tbl-run_limits)|理算限額用量|[圖 20](#fig-20)|[3NF](#nf-20)|
|[`limit_bases`](#tbl-limit_bases)|限額分攤依據|[圖 20](#fig-20)|[3NF](#nf-20)|
|[`review_candidates`](#tbl-review_candidates)|候選手術|[圖 21](#fig-21)|[3NF](#nf-21)|
|[`candidate_results`](#tbl-candidate_results)|候選手術處理結果|[圖 21](#fig-21)|[3NF](#nf-21)|
|[`run_reviews`](#tbl-run_reviews)|理算覆核|[圖 21](#fig-21)|[3NF](#nf-21)|
|[`rule_conclusions`](#tbl-rule_conclusions)|規則建議結果|[圖 21](#fig-21)|[3NF](#nf-21)|
|[`decision_exceptions`](#tbl-decision_exceptions)|例外核准|[圖 21](#fig-21)|[3NF](#nf-21)|
|[`claim_decisions`](#tbl-claim_decisions)|理賠決定|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`decision_evidence`](#tbl-decision_evidence)|理賠決定憑據|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`decision_deaths`](#tbl-decision_deaths)|核賠採用身故查證|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`decision_causes`](#tbl-decision_causes)|核賠採用事故原因|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`decision_findings`](#tbl-decision_findings)|核賠採用失能與長照認定|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`decision_survival`](#tbl-decision_survival)|核賠採用生存查證|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`decision_losses`](#tbl-decision_losses)|核定損失|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`decision_seals`](#tbl-decision_seals)|理賠決定封存|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`decision_notices`](#tbl-decision_notices)|理賠決定通知|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`limit_movements`](#tbl-limit_movements)|限額異動|[圖 22](#fig-22)|[3NF](#nf-22)|
|[`beneficiary_findings`](#tbl-beneficiary_findings)|給付權利人認定|[圖 23](#fig-23)|[3NF](#nf-23)|
|[`beneficiary_finding_evidence`](#tbl-beneficiary_finding_evidence)|給付權利認定憑據|[圖 23](#fig-23)|[3NF](#nf-23)|
|[`benefit_obligations`](#tbl-benefit_obligations)|保險給付義務|[圖 23](#fig-23)|[3NF](#nf-23)|
|[`period_rights`](#tbl-period_rights)|各版給付權利|[圖 23](#fig-23)|[3NF](#nf-23)|
|[`awarded_benefits`](#tbl-awarded_benefits)|核定給付內容|[圖 23](#fig-23)|[3NF](#nf-23)|
|[`premium_waivers`](#tbl-premium_waivers)|保費豁免|[圖 23](#fig-23)|[3NF](#nf-23)|
|[`waiver_events`](#tbl-waiver_events)|豁免狀態異動|[圖 23](#fig-23)|[3NF](#nf-23)|
|[`fund_redemptions`](#tbl-fund_redemptions)|基金贖回|[圖 23](#fig-23)|[3NF](#nf-23)|
|[`benefit_installments`](#tbl-benefit_installments)|保險給付期次|[圖 24](#fig-24)|[3NF](#nf-24)|
|[`installment_survival`](#tbl-installment_survival)|期次生存查證|[圖 24](#fig-24)|[3NF](#nf-24)|
|[`installment_findings`](#tbl-installment_findings)|期次失能與長照認定|[圖 24](#fig-24)|[3NF](#nf-24)|
|[`installment_events`](#tbl-installment_events)|期次付款管制|[圖 24](#fig-24)|[3NF](#nf-24)|
|[`benefit_allocations`](#tbl-benefit_allocations)|給付權利人分配明細|[圖 24](#fig-24)|[3NF](#nf-24)|
|[`settlement_adjustments`](#tbl-settlement_adjustments)|給付結算調整|[圖 24](#fig-24)|[3NF](#nf-24)|
|[`late_interest_calculations`](#tbl-late_interest_calculations)|遲延利息理算|[圖 25](#fig-25)|[3NF](#nf-25)|
|[`interest_suspensions`](#tbl-interest_suspensions)|停計期間|[圖 25](#fig-25)|[3NF](#nf-25)|
|[`interest_segments`](#tbl-interest_segments)|計息區段|[圖 25](#fig-25)|[3NF](#nf-25)|
|[`late_interest_decisions`](#tbl-late_interest_decisions)|遲延利息核定|[圖 25](#fig-25)|[3NF](#nf-25)|
|[`settlement_authorizations`](#tbl-settlement_authorizations)|結算調整授權|[圖 26](#fig-26)|[3NF](#nf-26)|
|[`fx_confirmations`](#tbl-fx_confirmations)|匯率確認|[圖 26](#fig-26)|[3NF](#nf-26)|
|[`payment_instructions`](#tbl-payment_instructions)|付款指示|[圖 26](#fig-26)|[3NF](#nf-26)|
|[`instruction_lines`](#tbl-instruction_lines)|付款指示明細|[圖 26](#fig-26)|[3NF](#nf-26)|
|[`payment_events`](#tbl-payment_events)|付款狀態異動|[圖 26](#fig-26)|[3NF](#nf-26)|
|[`payouts`](#tbl-payouts)|實際付款|[圖 26](#fig-26)|[3NF](#nf-26)|
|[`payout_lines`](#tbl-payout_lines)|實付明細|[圖 26](#fig-26)|[3NF](#nf-26)|
|[`payout_reversals`](#tbl-payout_reversals)|付款沖正|[圖 26](#fig-26)|[3NF](#nf-26)|
|[`interest_returns`](#tbl-interest_returns)|溢付利息收回|[圖 26](#fig-26)|[3NF](#nf-26)|
|[`claim_recoveries`](#tbl-claim_recoveries)|理賠回收|[圖 27](#fig-27)|[3NF](#nf-27)|
|[`decision_recoveries`](#tbl-decision_recoveries)|改判追收|[圖 27](#fig-27)|[3NF](#nf-27)|
|[`recovery_sources`](#tbl-recovery_sources)|追收來源|[圖 27](#fig-27)|[3NF](#nf-27)|
|[`decision_offsets`](#tbl-decision_offsets)|改判沖減|[圖 27](#fig-27)|[3NF](#nf-27)|
|[`collection_authorities`](#tbl-collection_authorities)|代領授權|[圖 27](#fig-27)|[3NF](#nf-27)|
|[`recovery_releases`](#tbl-recovery_releases)|追收沖銷|[圖 27](#fig-27)|[3NF](#nf-27)|
|[`recovery_receipts`](#tbl-recovery_receipts)|理賠回收款實收|[圖 27](#fig-27)|[3NF](#nf-27)|
|[`recovery_applications`](#tbl-recovery_applications)|回收款分攤|[圖 27](#fig-27)|[3NF](#nf-27)|
|[`journal_entries`](#tbl-journal_entries)|會計分錄|[圖 28](#fig-28)|[3NF](#nf-28)|
|[`journal_lines`](#tbl-journal_lines)|分錄明細|[圖 28](#fig-28)|[3NF](#nf-28)|
|[`review_cases`](#tbl-review_cases)|審查事項|[圖 28](#fig-28)|[3NF](#nf-28)|
|[`review_evidence`](#tbl-review_evidence)|審查憑據|[圖 28](#fig-28)|[3NF](#nf-28)|
|[`review_decisions`](#tbl-review_decisions)|審查所涉原決定|[圖 28](#fig-28)|[3NF](#nf-28)|
|[`review_outcomes`](#tbl-review_outcomes)|審查結論|[圖 28](#fig-28)|[3NF](#nf-28)|


必填代表 NOT NULL。配對表的父列更新鎖由服務維護。未另列更新方式的歷程表均僅新增。完整外鍵及限制見第 6 節。

<a id="dict-1"></a>

### 1　主體與組織

<a id="tbl-parties"></a>

#### `parties`　主體

一位自然人或一個組織

可更新，須比對更新鎖版次。PK `(party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `party_id` PK | `uuid` | 是 | 主體鍵 | 同名同號仍能分戶 |
| `party_kind` | `text` | 是 | 主體類別 | 身分查證時分流自然人與組織 |
| `display_name` | `text` | 是 | 登錄名稱 | 供人工辨認同號候選與核對收款人 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一位自然人或一個組織，避免以舊資料覆蓋新值 |

<a id="tbl-persons"></a>

#### `persons`　自然人

一位自然人的身分查證資料

可更新，須比對更新鎖版次。PK `(party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `party_id` PK FK | `uuid` | 是 | 自然人鍵 | 以共用主體鍵承接身分查證與生存查核 |
| `birth_date` | `date` | 否 | 出生日期 | 自然人重號時比對，缺漏須覆核 |
| `gender_code` | `text` | 否 | 證載性別碼 | 重號時獨立核對，缺漏須覆核 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一位自然人的身分查證資料，避免以舊資料覆蓋新值 |

- `(party_id)` → `parties(party_id)`

<a id="tbl-party_identifiers"></a>

#### `party_identifiers`　主體識別資料

一個主體在一個核發範圍持有的一個有效識別

配對增刪，父列更新鎖取自 `parties`。PK `(party_id, identifier_scheme, identifier_value)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `party_id` PK FK | `uuid` | 是 | 持有人 | 允許同號對應不同主體 |
| `identifier_scheme` PK | `text` | 是 | 證件制度碼 | 限定核發法域、機構及證件種類的號碼空間 |
| `identifier_value` PK | `text` | 是 | 標準化識別號碼 | 保留前導零以找齊候選 |

- `(party_id)` → `parties(party_id)`

<a id="tbl-organizations"></a>

#### `organizations`　組織

一個以組織身分參與保險業務的主體

僅新增，保留原紀錄。PK `(party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `party_id` PK FK | `uuid` | 是 | 組織鍵 | 讓部門只能隸屬組織，名稱沿用主體主檔 |

- `(party_id)` → `parties(party_id)`

<a id="tbl-organization_units"></a>

#### `organization_units`　組織單位

一個組織內具穩定識別的單位

僅新增，保留原紀錄。PK `(unit_id)`　UK `(organization_id, unit_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `unit_id` PK | `uuid` | 是 | 單位鍵 | 改名或改隸後仍可辨認原單位 |
| `organization_id` FK UK | `uuid` | 是 | 所屬組織 | 區分不同公司內的同碼部門 |
| `unit_code` UK | `text` | 是 | 組織內代碼 | 連接來源組織名錄並防止同組織重號 |

- `(organization_id)` → `organizations(party_id)`

<a id="tbl-unit_names"></a>

#### `unit_names`　單位名稱

一個單位自某日起使用的名稱版本

僅新增，保留原紀錄。PK `(unit_id, valid_from, recorded_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `unit_id` PK FK | `uuid` | 是 | 單位鍵 | 沿用組織歸屬與代碼 |
| `valid_from` PK | `date` | 是 | 名稱生效日 | 還原改名前的部門名稱 |
| `recorded_at` PK | `timestamptz` | 是 | 登錄時間 | 區分追溯更正與原有記載 |
| `unit_name` | `text` | 是 | 單位名稱 | 按歷史基準顯示實際名稱 |

- `(unit_id)` → `organization_units(unit_id)`

<a id="tbl-organization_unit_relations"></a>

#### `organization_unit_relations`　單位關聯

一個單位自某日起的直接上級版本

僅新增，保留原紀錄。PK `(child_unit_id, valid_from, recorded_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `child_unit_id` PK FK | `uuid` | 是 | 下級單位 | 限定此次異動影響的節點 |
| `valid_from` PK | `date` | 是 | 異動生效日 | 判斷事故或派案當時的層級 |
| `recorded_at` PK | `timestamptz` | 是 | 登錄時間 | 保留遲報改隸前的組織結構 |
| `parent_unit_id` FK | `uuid` | 否 | 直接上級 | 追溯管理責任，空值明示為根節點 |

- `(child_unit_id)` → `organization_units(unit_id)`
- `(parent_unit_id)` → `organization_units(unit_id)`

<a id="tbl-party_roles"></a>

#### `party_roles`　組織角色

一個主體在特定組織情境下的一段業務角色版本

僅新增，保留原紀錄。PK `(party_id, organization_id, role_code, valid_from, recorded_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `party_id` PK FK | `uuid` | 是 | 角色持有人 | 個人或組織均可擔任多個角色 |
| `organization_id` PK FK | `uuid` | 是 | 角色所屬組織 | 區分同一人對不同機構的代理或服務關係 |
| `role_code` PK | `text` | 是 | 業務角色 | 識別承保、經代或服務等權責 |
| `valid_from` PK | `date` | 是 | 起始日 | 區分多段角色關係 |
| `recorded_at` PK | `timestamptz` | 是 | 登錄時間 | 還原當時已知的角色 |
| `valid_until` | `date` | 否 | 終止首日 | 判斷當時是否仍在任 |

- `(party_id)` → `parties(party_id)`
- `(organization_id)` → `organizations(party_id)`

<a id="tbl-party_assignments"></a>

#### `party_assignments`　任職及成員歸屬

一位自然人在一個單位的一段任職或成員歸屬版本

僅新增，保留原紀錄。PK `(assignment_id)`　UK `(party_id, unit_id, assignment_code, valid_from, recorded_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `assignment_id` PK | `uuid` | 是 | 任職版本鍵 | 供理算固定引用當時採用的紀錄 |
| `party_id` FK UK | `uuid` | 是 | 人員鍵 | 同一人可兼任或分期調任 |
| `unit_id` FK UK | `uuid` | 是 | 所屬單位 | 由單位回查所屬組織與當時上級 |
| `assignment_code` UK | `text` | 是 | 任職性質 | 區分團體成員、承辦人、核決人等身分 |
| `valid_from` UK | `date` | 是 | 生效日 | 區分離職後再加入的期間 |
| `recorded_at` UK | `timestamptz` | 是 | 登錄時間 | 重演先前理算所知的調動 |
| `valid_until` | `date` | 否 | 離任首日 | 限制退保或調職前的任職範圍 |

- `(party_id)` → `persons(party_id)`
- `(unit_id)` → `organization_units(unit_id)`

<a id="dict-2"></a>

### 2　憑據與身分查證

<a id="tbl-evidence_sources"></a>

#### `evidence_sources`　憑據來源

一個可回查原件的來源系統或通報管道

可更新，須比對更新鎖版次。PK `(source_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `source_code` PK | `text` | 是 | 來源代碼 | 區分不同系統的同號紀錄 |
| `source_name` | `text` | 是 | 來源名稱 | 讓覆核者辨識原件由哪個管道取得 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一個可回查原件的來源系統或通報管道，避免以舊資料覆蓋新值 |

<a id="tbl-evidence_types"></a>

#### `evidence_types`　憑據類別

一種憑據內容類型

可更新，須比對更新鎖版次。PK `(type_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `type_code` PK | `text` | 是 | 類型碼 | 以資料新增診斷書、通報或其他文件種類 |
| `type_name` | `text` | 是 | 類型名稱 | 供身分查證與理賠顯示憑據意義 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一種憑據內容類型，避免以舊資料覆蓋新值 |

<a id="tbl-evidence_records"></a>

#### `evidence_records`　來源憑據

一份來源文件或訊息的一個不可變版本

僅新增，保留原紀錄。PK `(evidence_id)`　UK `(source_code, source_ref, version_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `evidence_id` PK | `uuid` | 是 | 憑據鍵 | 讓不同業務共用同一版本，不複製來源資料 |
| `source_code` FK UK | `text` | 是 | 來源代碼 | 指定原件查詢管道與號碼範圍 |
| `source_ref` UK | `text` | 是 | 外部紀錄鍵 | 以來源提供的文件號或訊息鍵回查原件 |
| `version_ref` UK | `text` | 是 | 來源版本鍵 | 更正或撤回後仍可定位當時採用的版本 |
| `type_code` FK | `text` | 是 | 內容類型 | 區分同一來源送來的多種憑據 |
| `issuer_party_id` FK | `uuid` | 否 | 出具主體 | 有可靠資料時識別真正出具者，避免把轉送者當出具者 |
| `received_at` | `timestamptz` | 是 | 首次收件時間 | 檢查當次裁定是否已取得該版本 |

- `(source_code)` → `evidence_sources(source_code)`
- `(type_code)` → `evidence_types(type_code)`
- `(issuer_party_id)` → `parties(party_id)`

<a id="tbl-identity_evidence"></a>

#### `identity_evidence`　待查證身分記載

一份待歸戶的來源身分記載

僅新增，保留原紀錄。PK `(identity_entry_id)`　UK `(evidence_id, entry_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `identity_entry_id` PK | `uuid` | 是 | 身分記載鍵 | 定位同一份批次通報內的一名申報對象 |
| `evidence_id` FK UK | `uuid` | 是 | 原始憑據 | 取得這項申報實際出自的來源版本 |
| `entry_no` UK | `integer` | 是 | 來源項次 | 同一版本內逐筆定位申報並防止重匯 |
| `party_kind` | `text` | 是 | 來源申報類別 | 未歸戶前即可排除不適用的主體 |
| `identifier_scheme` | `text` | 是 | 來源證件制度 | 界定本次查核範圍 |
| `identifier_value` | `text` | 是 | 來源號碼比對值 | 尚未核定持有人也可收件 |
| `birth_date` | `date` | 否 | 來源所載生日 | 保留與核實資料的差異 |
| `gender_code` | `text` | 否 | 來源所載性別 | 保留獨立比對依據 |

- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-identity_reviews"></a>

#### `identity_reviews`　身分查證結果

對一筆來源所作的一次人工決定

僅新增，保留原紀錄。PK `(identity_entry_id, reviewed_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `identity_entry_id` PK FK | `uuid` | 是 | 來源鍵 | 指明覆核哪份申報 |
| `reviewed_at` PK | `timestamptz` | 是 | 裁定時間 | 保留歷次改判並定位最新結果 |
| `party_id` FK | `uuid` | 否 | 核定主體 | 核准時指定，拒絕歸戶時留空 |
| `reviewer_ref` | `text` | 是 | 覆核人 | 辨識承擔歸戶責任的人 |
| `reason` | `text` | 是 | 裁定依據 | 解釋同號取捨或拒絕的原因 |

- `(identity_entry_id)` → `identity_evidence(identity_entry_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-identity_review_evidence"></a>

#### `identity_review_evidence`　身分查證憑據

一筆身分查證引用的一份憑據

僅新增，保留原紀錄。PK `(identity_entry_id, reviewed_at, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `identity_entry_id` PK FK | `uuid` | 是 | 身分記載鍵 | 辨認批次通報中的受查項目 |
| `reviewed_at` PK FK | `timestamptz` | 是 | 裁定時間 | 區分初核與後續改判所見的資料 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 審查時額外查閱的身分證明 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(identity_entry_id, reviewed_at)` → `identity_reviews(identity_entry_id, reviewed_at)`

<a id="dict-3"></a>

### 3　契約與承保對象

<a id="tbl-policy_versions"></a>

#### `policy_versions`　保險契約版本

保險契約版本，定位本次適用的契約內容

僅新增，保留原紀錄。PK `(policy_version_ref)`　UK `(policy_ref, version_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `policy_version_ref` PK | `text` | 是 | 版本鍵 | 使不同案件可引用相同的歷史條款 |
| `policy_ref` UK | `text` | 是 | 保單識別 | 跨版次查詢同一契約的歷次給付 |
| `version_code` UK | `text` | 是 | 版次 | 辨識同張保單的異動先後及來源版號 |

<a id="tbl-policy_roles"></a>

#### `policy_roles`　保險契約關係人

保險契約關係人，一個契約版本中的一項角色

僅新增，保留原紀錄。PK `(policy_version_ref, party_id, role_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `policy_version_ref` PK FK | `text` | 是 | 版本鍵 | 保留當時的契約關係 |
| `party_id` PK FK | `uuid` | 是 | 關係人 | 辨識要保人、被保人或團體成員 |
| `role_code` PK | `text` | 是 | 契約角色 | 一人可同時具備多種身分 |

- `(policy_version_ref)` → `policy_versions(policy_version_ref)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-risk_objects"></a>

#### `risk_objects`　實體財物

一件可識別的實體財物

可更新，須比對更新鎖版次。PK `(object_id)`　UK `(object_kind, object_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `object_id` PK | `uuid` | 是 | 財物鍵 | 同一標的可跨保單或事故追蹤 |
| `object_kind` UK | `text` | 是 | 財物類別 | 辨別車輛、建物、設備與貨物等 |
| `object_ref` UK | `text` | 是 | 類別內的財物識別 | 以穩定來源鍵辨識不同物件 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一件可識別的實體財物，避免以舊資料覆蓋新值 |

<a id="tbl-insured_subjects"></a>

#### `insured_subjects`　保險標的

保險標的，可由多個承保項目引用

僅新增，保留原紀錄。PK `(subject_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK | `uuid` | 是 | 標的鍵 | 統一識別人、財物、審理單元、利益或群體 |
| `subject_type` | `text` | 是 | 標的類別 | 指定唯一適用的子型並檢查歸屬 |

<a id="tbl-subject_parties"></a>

#### `subject_parties`　主體標的

一個以具名主體為對象的標的

僅新增，保留原紀錄。PK `(subject_id)`　UK `(party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 讓保障指向該具名主體 |
| `party_id` FK UK | `uuid` | 是 | 主體鍵 | 直接沿用既有自然人或組織，不複製身分 |

- `(subject_id)` → `insured_subjects(subject_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-subject_properties"></a>

#### `subject_properties`　財物標的

一個實體財物標的

僅新增，保留原紀錄。PK `(subject_id)`　UK `(object_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 為承保財物提供共用參照 |
| `object_id` FK UK | `uuid` | 是 | 財物鍵 | 核對列明車輛、房屋或設備 |

- `(subject_id)` → `insured_subjects(subject_id)`
- `(object_id)` → `risk_objects(object_id)`

<a id="tbl-subject_liabilities"></a>

#### `subject_liabilities`　法律責任標的

一方在特定範圍內的法律責任

僅新增，保留原紀錄。PK `(subject_id)`　UK `(party_id, scope_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 將審理單元與受損物分開 |
| `party_id` FK UK | `uuid` | 是 | 賠償責任主體 | 指出法律責任歸屬的自然人或組織 |
| `scope_ref` UK | `text` | 是 | 責任範圍參照 | 區分同一方不同場所、車輛或活動的法律責任 |

- `(subject_id)` → `insured_subjects(subject_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-subject_interests"></a>

#### `subject_interests`　經濟利益標的

一方持有的一項經濟利益

僅新增，保留原紀錄。PK `(subject_id)`　UK `(party_id, interest_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 辨識可獨立承保的利益 |
| `party_id` FK UK | `uuid` | 是 | 利益持有人 | 辨認利益歸屬 |
| `interest_ref` UK | `text` | 是 | 利益參照 | 區分同一持有人的不同營業利益 |

- `(subject_id)` → `insured_subjects(subject_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-subject_groups"></a>

#### `subject_groups`　群體標的

一組以資格條件界定的未具名標的

僅新增，保留原紀錄。PK `(subject_id)`　UK `(rule_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 承保時無須預建成員名單 |
| `rule_ref` UK | `text` | 是 | 資格規則版本鍵 | 回查適用的乘客、員工或眷屬定義 |

- `(subject_id)` → `insured_subjects(subject_id)`

<a id="dict-4"></a>

### 4　險種、附約與給付項目

<a id="tbl-policy_coverages"></a>

#### `policy_coverages`　承保項目

承保項目，保險契約版本內的一筆明細

僅新增，保留原紀錄。PK `(coverage_id)`　UK `(policy_version_ref, coverage_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK | `uuid` | 是 | 承保項目鍵 | 給各版保障獨立識別以防跨版誤掛 |
| `policy_version_ref` FK UK | `text` | 是 | 契約版本 | 鎖定適用的保障內容 |
| `coverage_scope` | `text` | 是 | 保障範圍 | 即使名冊尚空也能辨識團體保障 |
| `coverage_ref` UK | `text` | 是 | 版內保障項次 | 同一商品在同版可重複投保，按契約明細區分 |
| `component_kind` | `text` | 是 | 承保項目類型 | 辨別主約、附約與批單或附加條款 |
| `product_version_ref` | `text` | 是 | 商品或條款版鍵 | 取得當時發行內容 |

- `(policy_version_ref)` → `policy_versions(policy_version_ref)`

<a id="tbl-coverage_subjects"></a>

#### `coverage_subjects`　承保對象

某項保障承保的一個標的

僅新增，保留原紀錄。PK `(coverage_id, subject_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 同一標的可適用多個保障 |
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 同一保障可同時承保多個標的 |

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(subject_id)` → `insured_subjects(subject_id)`

<a id="tbl-coverage_relations"></a>

#### `coverage_relations`　承保項目關聯

一條契約依附或修改關係

僅新增，保留原紀錄。PK `(coverage_id, related_coverage_id, relation_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 識別新增條件的契約項次 |
| `related_coverage_id` PK FK | `uuid` | 是 | 被作用項次 | 一條款可修改多個險種 |
| `relation_code` PK | `text` | 是 | 關係種類 | 區分依附與修改 |

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(related_coverage_id)` → `policy_coverages(coverage_id)`

<a id="tbl-coverage_effectivity"></a>

#### `coverage_effectivity`　承保效力異動

一個承保項目效力變動點的登錄版本

僅新增，保留原紀錄。PK `(coverage_id, effective_on, recorded_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 同保單各險種效力可不同 |
| `effective_on` PK | `date` | 是 | 效力起日 | 自此日適用至下一個變動點 |
| `recorded_at` PK | `timestamptz` | 是 | 入庫時間 | 保留追溯更正前的可見狀態 |
| `status_code` | `text` | 是 | 效力狀態 | 區別有效、停效與終止，復效另記有效 |

- `(coverage_id)` → `policy_coverages(coverage_id)`

<a id="tbl-benefit_types"></a>

#### `benefit_types`　給付種類

跨商品共用的一種給付

僅新增，保留原紀錄。PK `(benefit_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `benefit_code` PK | `text` | 是 | 給付種類碼 | 讓不同商品相同類型可彙整 |
| `benefit_name` | `text` | 是 | 顯示名稱 | 讓審查員辨讀給付種類 |

<a id="tbl-coverage_benefits"></a>

#### `coverage_benefits`　保險給付項目

保險給付項目，該承保項目實際包含的一個給付項次

僅新增，保留原紀錄。PK `(coverage_id, benefit_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 定位實際承保來源 |
| `benefit_ref` PK | `text` | 是 | 項次 | 同類型可重複投保 |
| `benefit_code` FK | `text` | 是 | 給付種類 | 區分給付語意與項次 |
| `terms_ref` | `text` | 是 | 約定版本 | 固定適用計畫、保額與條款原件 |
| `expense_pool` | `text` | 否 | 實支共用範圍 | 契約指定同一費用不可重複耗用的群組，定額留空 |

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(benefit_code)` → `benefit_types(benefit_code)`

<a id="tbl-benefit_term_applications"></a>

#### `benefit_term_applications`　給付條款適用

修改既有給付的條款

僅新增，保留原紀錄。PK `(coverage_id, benefit_ref, modifier_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 界定被修改的契約項次 |
| `benefit_ref` PK FK | `text` | 是 | 項次 | 同險種不同給付可受不同條款影響 |
| `modifier_id` PK FK | `uuid` | 是 | 修改條款 | 只變更規則時不另開給付 |

- `(modifier_id)` → `policy_coverages(coverage_id)`
- `(coverage_id, benefit_ref)` → `coverage_benefits(coverage_id, benefit_ref)`

<a id="tbl-benefit_subjects"></a>

#### `benefit_subjects`　給付適用對象

可適用某一契約給付的承保對象

僅新增，保留原紀錄。PK `(coverage_id, benefit_ref, subject_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 核對同一保障的給付及標的 |
| `benefit_ref` PK FK | `text` | 是 | 項次 | 限定同險種不同給付的適用對象 |
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 明列承保對象，團體可用集合標的 |

- `(coverage_id, subject_id)` → `coverage_subjects(coverage_id, subject_id)`
- `(coverage_id, benefit_ref)` → `coverage_benefits(coverage_id, benefit_ref)`

<a id="dict-5"></a>

### 5　團險與方案

<a id="tbl-group_coverage_units"></a>

#### `group_coverage_units`　團險承保單位

一項保障適用的一個團體單位

僅新增，保留原紀錄。PK `(coverage_id, unit_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 定位承保版本與適用條款 |
| `unit_id` PK FK | `uuid` | 是 | 承保單位 | 限定哪些單位的成員可適用 |
| `plan_ref` | `text` | 是 | 單位方案參照 | 同一保障按單位選用對應給付方案與保額規則 |

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(unit_id)` → `organization_units(unit_id)`

<a id="tbl-group_enrollments"></a>

#### `group_enrollments`　團險加退保

一名被保險人在一項團體保障下的一段加保版本

僅新增，保留原紀錄。PK `(enrollment_id)`　UK `(coverage_id, insured_id, member_id, valid_from, recorded_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `enrollment_id` PK | `uuid` | 是 | 加保版本鍵 | 固定引用核賠時採認的投保名冊 |
| `coverage_id` FK UK | `uuid` | 是 | 承保項目鍵 | 區分同人不同主附約的保障期間 |
| `insured_id` FK UK | `uuid` | 是 | 被保險人 | 區別實際被保險人與提供資格的員工 |
| `member_id` FK UK | `uuid` | 是 | 資格成員 | 眷屬可經由另一位成員取得資格 |
| `valid_from` UK | `date` | 是 | 加保日 | 確定保障起點 |
| `recorded_at` UK | `timestamptz` | 是 | 登錄時間 | 區分追溯加退保與原先認知 |
| `valid_until` | `date` | 否 | 退保首日 | 核對保障是否已終止 |

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(insured_id)` → `persons(party_id)`
- `(member_id)` → `persons(party_id)`

<a id="tbl-enrollment_evidence"></a>

#### `enrollment_evidence`　加退保憑據

一筆加保版本所採用的一份來源文件

僅新增，保留原紀錄。PK `(enrollment_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `enrollment_id` PK FK | `uuid` | 是 | 加保版本鍵 | 分開原名冊與更正名冊的佐證 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 同一份名冊可供多位成員引用 |

- `(enrollment_id)` → `group_enrollments(enrollment_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-group_exclusions"></a>

#### `group_exclusions`　團險資格排除

團險未具資格的查證結果

僅新增，保留原紀錄。PK `(run_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 無有效名冊時仍可作成有據拒賠 |
| `reason` | `text` | 是 | 排除依據 | 區分查無資格與資料不足 |

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-plan_benefits"></a>

#### `plan_benefits`　團險方案給付

團險方案內實際開放的給付

僅新增，保留原紀錄。PK `(plan_ref, coverage_id, benefit_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `plan_ref` PK | `text` | 是 | 方案版本 | 區分單位及職等適用方案 |
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 限定該方案使用的實際投保項次 |
| `benefit_ref` PK FK | `text` | 是 | 給付項次 | 辨別同方案內的保障差異 |

- `(coverage_id, benefit_ref)` → `coverage_benefits(coverage_id, benefit_ref)`

<a id="dict-6"></a>

### 6　給付規則與判準

<a id="tbl-calculation_rule_versions"></a>

#### `calculation_rule_versions`　理算規則版本

一項給付規則的不可變版本

僅新增，保留原紀錄。PK `(rule_version_id)`　UK `(rule_code, version_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `rule_version_id` PK | `uuid` | 是 | 規則版本鍵 | 定位公式與條款的確切版本 |
| `rule_code` UK | `text` | 是 | 規則碼 | 區分不同契約判斷及理算方式 |
| `version_code` UK | `text` | 是 | 規則版次 | 同一規則可有追溯修訂 |
| `valid_from` | `date` | 是 | 生效首日 | 按事故事實或到期日選版 |
| `valid_until` | `date` | 否 | 失效首日 | 界定舊制截止點 |
| `recorded_at` | `timestamptz` | 是 | 登錄時點 | 重演時排除事後發布的版本 |
| `artifact_ref` | `text` | 是 | 規則原件參照 | 回查不可變公式、取整及限額條件 |

<a id="tbl-benefit_rules"></a>

#### `benefit_rules`　保險給付規則

保險給付規則，一個給付項目可用的一版規則包

僅新增，保留原紀錄。PK `(coverage_id, benefit_ref, rule_version_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 同商品投保條件可不同 |
| `benefit_ref` PK FK | `text` | 是 | 項次 | 限定可選的給付規則 |
| `rule_version_id` PK FK | `uuid` | 是 | 規則版本 | 支援多個時段或條款組合 |

- `(rule_version_id)` → `calculation_rule_versions(rule_version_id)`
- `(coverage_id, benefit_ref)` → `coverage_benefits(coverage_id, benefit_ref)`

<a id="tbl-rule_modifiers"></a>

#### `rule_modifiers`　規則包修改條款

一個規則包實際包含的一項修改

僅新增，保留原紀錄。PK `(rule_version_id, modifier_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `rule_version_id` PK FK | `uuid` | 是 | 版本鍵 | 將計算內容與適用條款比對 |
| `modifier_id` PK FK | `uuid` | 是 | 條款鍵 | 同一包可組合多個修改 |

- `(rule_version_id)` → `calculation_rule_versions(rule_version_id)`
- `(modifier_id)` → `policy_coverages(coverage_id)`

<a id="tbl-benefit_criteria"></a>

#### `benefit_criteria`　給付要件

給付要件，一項給付必須審查的一個條款判準

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `coverage_id` | uuid | 是 | 承保項目鍵 |
| `benefit_ref` | text | 是 | 保障內給付項次 |
| `criterion_ref` | text | 是 | 不可變的條款判準版本 |

<a id="tbl-criterion_outcomes"></a>

#### `criterion_outcomes`　判準允許結果

此判準允許的一個結果

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `criterion_ref` | text | 是 | 不可變的條款判準版本 |
| `result_code` | text | 是 | 分類或符合性代碼 |

<a id="tbl-benefit_coordination_rules"></a>

#### `benefit_coordination_rules`　給付項目協調規則

僅新增。PK `(coverage_id,benefit_ref,rule_version_id)`

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `coverage_id` | uuid | 是 | 目標承保項目鍵 |
| `benefit_ref` | text | 是 | 目標給付項次 |
| `rule_version_id` | uuid | 是 | 對應條款的理算規則版本 |
| `mode_code` | text | 是 | 指定差額、擇高、互斥或給付終止 |

<a id="tbl-benefit_dependencies"></a>

#### `benefit_dependencies`　給付項目間的扣抵與互斥

僅新增。PK `(coverage_id,benefit_ref,rule_version_id,source_coverage_id,source_benefit_ref)`

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `coverage_id` | uuid | 是 | 目標承保項目鍵 |
| `benefit_ref` | text | 是 | 目標給付項次 |
| `rule_version_id` | uuid | 是 | 對應條款的理算規則版本 |
| `source_coverage_id` | uuid | 是 | 須查核的來源承保項目 |
| `source_benefit_ref` | text | 是 | 須查核的來源給付項次 |

<a id="tbl-benefit_deadline_rules"></a>

#### `benefit_deadline_rules`　給付期限規則

給付項目可採的時限及利息規則

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `coverage_id` | uuid | 是 | 承保項目鍵 |
| `benefit_ref` | text | 是 | 保障內給付項次 |
| `rule_ref` | text | 是 | 含法域、適用日曆、利率表與捨入方式的不可變版本 |

<a id="tbl-required_reviews"></a>

#### `required_reviews`　必要覆核

規則包要求的一個審查關卡

僅新增，保留原紀錄。PK `(rule_version_id, stage_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `rule_version_id` PK FK | `uuid` | 是 | 規則包 | 固定本版強制流程 |
| `stage_code` PK | `text` | 是 | 關卡碼 | 對應審查歷程並要求完成 |

- `(rule_version_id)` → `calculation_rule_versions(rule_version_id)`

<a id="tbl-expense_caps"></a>

#### `expense_caps`　純實支給付項目

限同幣別純實支的項目

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `coverage_id` | uuid | 是 | 承保項目鍵 |
| `benefit_ref` | text | 是 | 保障內給付項次 |

<a id="dict-7"></a>

### 7　限額設定

<a id="tbl-limit_programs"></a>

#### `limit_programs`　限額制度

一種契約額度規則

僅新增，保留原紀錄。PK `(program_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `program_ref` PK | `text` | 是 | 規則版本 | 讓跨險種或跨契約共用同一額度制度 |
| `scope_kind` | `text` | 是 | 歸屬種類 | 區分個人、標的、家庭、保單、團體或每次事故等 |
| `unit_code` | `text` | 是 | 耗用單位 | 金額、日、次數或其他約定單位 |
| `currency_code` | `text` | 否 | 幣別 | 金額額度限定相同理賠幣 |
| `mode_code` | `text` | 是 | 核對方式 | NET |

<a id="tbl-limit_scopes"></a>

#### `limit_scopes`　限額歸屬範圍

一個實際共享額度的對象集合

僅新增，保留原紀錄。PK `(scope_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `scope_ref` PK | `text` | 是 | 範圍鍵 | 同戶或同團體跨案件持續共用 |
| `scope_kind` | `text` | 是 | 對象類別 | 驗證與額度制度相容 |
| `party_id` FK | `uuid` | 否 | 對象 | 個人或組織時核實所屬 |
| `incident_id` FK | `uuid` | 否 | 事故鍵 | 按事故共用時限定事件 |
| `subject_id` FK | `uuid` | 否 | 標的鍵 | 限定實際承保物或人 |

- `(party_id)` → `parties(party_id)`
- `(incident_id)` → `incidents(incident_id)`
- `(subject_id)` → `insured_subjects(subject_id)`

<a id="tbl-limit_accounts"></a>

#### `limit_accounts`　限額帳戶

同一制度、共享對象與期間的實際額度

僅新增，保留原紀錄。PK `(account_ref)`　UK `(program_ref, scope_ref, valid_from)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `account_ref` PK | `text` | 是 | 額度交易帳號 | 讓歷次耗用有固定歸屬 |
| `program_ref` FK UK | `text` | 是 | 制度鍵 | 決定耗用單位及核對方式 |
| `scope_ref` FK UK | `text` | 是 | 範圍鍵 | 防止多位團員互扣 |
| `valid_from` UK | `date` | 是 | 起日 | 辨別年度或條款週期 |
| `valid_until` | `date` | 是 | 迄日不含 | 隔離續期重置 |
| `ceiling` | `numeric(22,4)` | 是 | 上限 | 按制度單位檢查總耗用 |

- `(program_ref)` → `limit_programs(program_ref)`
- `(scope_ref)` → `limit_scopes(scope_ref)`

<a id="tbl-coverage_limits"></a>

#### `coverage_limits`　給付適用限額

契約給付適用的額度制度

僅新增，保留原紀錄。PK `(coverage_id, benefit_ref, program_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 區分險種 |
| `benefit_ref` PK FK | `text` | 是 | 項次 | 不同給付可共同受限 |
| `program_ref` PK FK | `text` | 是 | 制度鍵 | 一次給付可同受多種限制 |

- `(program_ref)` → `limit_programs(program_ref)`
- `(coverage_id, benefit_ref)` → `coverage_benefits(coverage_id, benefit_ref)`

<a id="dict-8"></a>

### 8　受理與分案

<a id="tbl-claim_submissions"></a>

#### `claim_submissions`　理賠申請

理賠申請，一次收件可包含多項請求

可更新，須比對更新鎖版次。PK `(submission_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `submission_id` PK | `uuid` | 是 | 送件鍵 | 串起同一份申請的所有項目 |
| `received_at` | `timestamptz` | 是 | 收件時間 | 確定處理期限起點 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一份收到的申請，避免以舊資料覆蓋新值 |

<a id="tbl-submission_items"></a>

#### `submission_items`　理賠請求項目

理賠請求項目，記錄申請人主張的單項請求

可更新，須比對更新鎖版次。PK `(item_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK | `uuid` | 是 | 理賠請求項目鍵 | 同類給付可分次或分人提出 |
| `submission_id` FK | `uuid` | 是 | 送件鍵 | 還原原件包含哪些項目 |
| `request_code` | `text` | 否 | 申請分類 | 原件僅敘述事故時可待查，不推定契約項目 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一份申請中的一項給付請求，避免以舊資料覆蓋新值 |

- `(submission_id)` → `claim_submissions(submission_id)`

<a id="tbl-item_parties"></a>

#### `item_parties`　請求項目關係人

某項申請的一名關係人及其角色

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, party_id, role_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 理賠請求項目鍵 | 同一送件各項當事人可不同 |
| `party_id` PK FK | `uuid` | 是 | 當事人 | 確認實際申請或代理主體 |
| `role_code` PK | `text` | 是 | 申請角色 | 區分申請人、代理人等法律身分 |

- `(item_id)` → `submission_items(item_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-item_evidence"></a>

#### `item_evidence`　請求項目憑據

一筆理賠請求項目引用的一份憑據

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 理賠請求項目鍵 | 同份送件中只有部分項目可能附有此件 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 申請人檢附的原件 |

- `(item_id)` → `submission_items(item_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-policy_claims"></a>

#### `policy_claims`　理賠案件

理賠案件，按保險契約版本受理

可更新，須比對更新鎖版次。PK `(claim_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK | `uuid` | 是 | 案件鍵 | 同一保單可多次出險 |
| `policy_version_ref` FK | `text` | 是 | 承保版本鍵 | 回查給付基準日適用的契約 |
| `currency_code` | `text` | 是 | 理賠幣別 | 界定本案各核定與給付金額 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一份按保單版本受理的案件，避免以舊資料覆蓋新值 |

- `(policy_version_ref)` → `policy_versions(policy_version_ref)`

<a id="tbl-claim_item_assignments"></a>

#### `claim_item_assignments`　請求項目分案

一案對一次理賠請求項目的分派

僅新增，保留原紀錄。PK `(claim_id, item_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK FK | `uuid` | 是 | 案件鍵 | 允許同一請求分送不同保單 |
| `item_id` PK FK | `uuid` | 是 | 理賠請求項目鍵 | 未開始比對前即可找出漏件 |
| `assigned_at` | `timestamptz` | 是 | 分派時間 | 界定待辦與比對的先後 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(item_id)` → `submission_items(item_id)`

<a id="tbl-claim_links"></a>

#### `claim_links`　案件關聯

兩個案件間的業務關係

僅新增，保留原紀錄。PK `(claim_id, related_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK FK | `uuid` | 是 | 原案 | 保留撤轉前來源 |
| `related_id` PK FK | `uuid` | 是 | 目的案 | 分拆、合併或跨版重開後追溯 |
| `link_code` | `text` | 是 | 關係 | 辨別拆、併及接續 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(related_id)` → `policy_claims(claim_id)`

<a id="tbl-claim_identities"></a>

#### `claim_identities`　案件採用身分查證

一案採用的一次身分查證裁定

僅新增，保留原紀錄。PK `(claim_id, identity_entry_id, reviewed_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK FK | `uuid` | 是 | 案件鍵 | 不同案件可採用不同覆核 |
| `identity_entry_id` PK FK | `uuid` | 是 | 申報鍵 | 定位同號候選的原始申報 |
| `reviewed_at` PK FK | `timestamptz` | 是 | 覆核時點 | 固定實際使用的身分查證版本 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(identity_entry_id, reviewed_at)` → `identity_reviews(identity_entry_id, reviewed_at)`

<a id="tbl-claim_targets"></a>

#### `claim_targets`　案件比對對象

一案納入保障比對的一個對象

僅新增，保留原紀錄。PK `(claim_id, subject_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK FK | `uuid` | 是 | 案件鍵 | 限定保單版本 |
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 找出已投保卻未建立審理單元的給付 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(subject_id)` → `insured_subjects(subject_id)`

<a id="tbl-claim_events"></a>

#### `claim_events`　案件狀態異動

案件的一次狀態轉移

僅新增，保留原紀錄。PK `(claim_id, event_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK FK | `uuid` | 是 | 管理對象 | 隔離各自的生命週期 |
| `event_no` PK | `integer` | 是 | 事件序號 | 按提交順序還原狀態 |
| `state_code` | `text` | 是 | 轉入狀態 | 記錄當次處理結果 |
| `occurred_at` | `timestamptz` | 是 | 發生時間 | 核對處理時限 |
| `actor_ref` | `text` | 是 | 執行者 | 追溯轉換責任 |
| `reason` | `text` | 否 | 原因 | 撤回、拒絕、重啟或失敗時說明依據 |

- `(claim_id)` → `policy_claims(claim_id)`

<a id="dict-9"></a>

### 9　事故與成因

<a id="tbl-incidents"></a>

#### `incidents`　申報事故

申報事故，可涉及多人及多項財物

可更新，須比對更新鎖版次。PK `(incident_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_id` PK | `uuid` | 是 | 事故鍵 | 同日同地仍可發生不同事故 |
| `reported_on_date` | `date` | 是 | 首報所載事件日 | 判斷適用的承保期間 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次可涉及多人及多項財物的事故，避免以舊資料覆蓋新值 |

<a id="tbl-incident_parties"></a>

#### `incident_parties`　事故關係人

一個主體參與一次事故

可更新，須比對更新鎖版次。PK `(incident_party_id)`　UK `(incident_id, party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK | `uuid` | 是 | 事故關係人鍵 | 讓醫療、身故及損失精確指向事件內的特定主體 |
| `incident_id` FK UK | `uuid` | 是 | 事故鍵 | 同一次事故可涉及多位當事人 |
| `party_id` FK UK | `uuid` | 是 | 主體鍵 | 允許自然人及組織以同一鍵參與 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一個主體參與一次事故，避免以舊資料覆蓋新值 |

- `(incident_id)` → `incidents(incident_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-incident_roles"></a>

#### `incident_roles`　事故角色

一名事故關係人所具的一項角色

配對增刪，父列更新鎖取自 `incident_parties`。PK `(incident_party_id, role_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 事故關係人鍵 | 限定角色所屬的事故及主體 |
| `role_code` PK | `text` | 是 | 事故角色 | 區分車主、駕駛、受害人、責任方及其他身分 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-incident_categories"></a>

#### `incident_categories`　事故類別

一次事故具有的一項性質

配對增刪，父列更新鎖取自 `incidents`。PK `(incident_id, category_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_id` PK FK | `uuid` | 是 | 事故鍵 | 同一事件可並列多種性質 |
| `category_code` PK | `text` | 是 | 性質碼 | 辨別身故、受傷等客觀事件 |

- `(incident_id)` → `incidents(incident_id)`

<a id="tbl-incident_causes"></a>

#### `incident_causes`　事故原因

一次事故的一項成因

配對增刪，父列更新鎖取自 `incidents`。PK `(incident_id, cause_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_id` PK FK | `uuid` | 是 | 事故鍵 | 容許多項成因並存 |
| `cause_code` PK | `text` | 是 | 成因碼 | 分辨同一事故的疾病及外因 |

- `(incident_id)` → `incidents(incident_id)`

<a id="tbl-item_incidents"></a>

#### `item_incidents`　請求項目與事故

理賠請求項目涵蓋的一次事故

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, incident_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 理賠請求項目鍵 | 一項給付可引用多起事實 |
| `incident_id` PK FK | `uuid` | 是 | 事故鍵 | 一次事故可用於多項請求 |

- `(item_id)` → `submission_items(item_id)`
- `(incident_id)` → `incidents(incident_id)`

<a id="tbl-incident_links"></a>

#### `incident_links`　事故關聯

一個先行事件與後續事件的事實關係

配對增刪，父列更新鎖取自 `incidents`。PK `(prior_id, subsequent_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `prior_id` PK FK | `uuid` | 是 | 先行事件 | 定位原傷害或失蹤事件 |
| `subsequent_id` PK FK | `uuid` | 是 | 後續事件 | 連到後續失能或身故 |

- `(prior_id)` → `incidents(incident_id)`
- `(subsequent_id)` → `incidents(incident_id)`

<a id="tbl-incident_revisions"></a>

#### `incident_revisions`　事故版本

一次事件發生日及原因的一次認定或更正

僅新增，保留原紀錄。PK `(revision_id)`　UK `(incident_id, recorded_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `revision_id` PK | `uuid` | 是 | 認定鍵 | 鎖定理算當時採信的版本 |
| `incident_id` FK UK | `uuid` | 是 | 事件鍵 | 串起同一事件所有更正 |
| `effective_on` | `date` | 是 | 事實發生日 | 界定當時應適用的契約 |
| `recorded_at` UK | `timestamptz` | 是 | 入庫時點 | 排除當時尚未知悉的更正 |

- `(incident_id)` → `incidents(incident_id)`

<a id="tbl-revision_causes"></a>

#### `revision_causes`　事故版本原因

事故版本採認的一個原因

僅新增，保留原紀錄。PK `(revision_id, cause_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `revision_id` PK FK | `uuid` | 是 | 版本鍵 | 更正時不改寫舊原因 |
| `cause_code` PK | `text` | 是 | 原因碼 | 同一版可有多因 |

- `(revision_id)` → `incident_revisions(revision_id)`

<a id="tbl-revision_evidence"></a>

#### `revision_evidence`　事故版本憑據

事故版本採用的一份憑據

僅新增，保留原紀錄。PK `(revision_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `revision_id` PK FK | `uuid` | 是 | 認定鍵 | 鎖定該次判斷 |
| `evidence_id` PK FK | `uuid` | 是 | 原件鍵 | 同版可採多份來源 |

- `(revision_id)` → `incident_revisions(revision_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-10"></a>

### 10　審理單元與派案

<a id="tbl-benefit_occurrences"></a>

#### `benefit_occurrences`　給付審理事由

給付審理事由，依條款須獨立審查的一次發生

僅新增，保留原紀錄。PK `(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK FK | `uuid` | 是 | 案件鍵 | 分案後各自展開 |
| `coverage_id` PK FK | `uuid` | 是 | 承保項目鍵 | 同名項目可屬不同附約 |
| `benefit_ref` PK FK | `text` | 是 | 給付項次 | 明確指定給付條款 |
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 區分受保對象 |
| `occurrence_ref` PK | `text` | 是 | 條款定義的發生鍵 | 依事故、住院、手術、損失、請求人或期別穩定編碼 |
| `basis_id` FK | `uuid` | 是 | 事實清單原件 | 回查分組依據及完整候選 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(basis_id)` → `evidence_records(evidence_id)`
- `(coverage_id, benefit_ref, subject_id)` → `benefit_subjects(coverage_id, benefit_ref, subject_id)`

<a id="tbl-claim_review_units"></a>

#### `claim_review_units`　理賠審理單元

理賠審理單元，可獨立核賠的申報事由與給付項目組合

可更新，須比對更新鎖版次。PK `(review_unit_id)`　UK `(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_unit_id` PK | `uuid` | 是 | 審理單元鍵 | 同一保障可分事件審定 |
| `claim_id` FK UK | `uuid` | 是 | 案件鍵 | 回查適用契約及幣別 |
| `coverage_id` FK UK | `uuid` | 是 | 承保項目鍵 | 與標的鍵合併參照保障承保清單 |
| `subject_id` FK UK | `uuid` | 是 | 適用標的 | 同一保障內定位本次請求審理的標的 |
| `benefit_ref` FK UK | `text` | 是 | 契約給付項次 | 同險種逐項審理且排除未投保項目 |
| `occurrence_ref` FK UK | `text` | 是 | 發生鍵 | 每一應審事實至多建立一次審理單元 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一案中一個可獨立核定的審理單元，避免以舊資料覆蓋新值 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)` → `benefit_occurrences(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)`

<a id="tbl-item_review_units"></a>

#### `item_review_units`　請求與審理單元

理賠請求項目與實際建立的審理單元的一個配對

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, review_unit_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 理賠請求項目鍵 | 可分送多張保單 |
| `review_unit_id` PK FK | `uuid` | 是 | 審理單元鍵 | 允許多個請求合併審查 |

- `(item_id)` → `submission_items(item_id)`
- `(review_unit_id)` → `claim_review_units(review_unit_id)`

<a id="tbl-review_unit_claimants"></a>

#### `review_unit_claimants`　理賠請求人

理賠請求人，主張該審理單元請求權的當事人

配對增刪，父列更新鎖取自 `claim_review_units`。PK `(review_unit_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_unit_id` PK FK | `uuid` | 是 | 審理單元鍵 | 按保障分辨同一人的不同請求 |
| `party_id` FK | `uuid` | 是 | 主張人 | 權利待查時也能受理，與核定受益人分開 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-review_unit_incidents"></a>

#### `review_unit_incidents`　審理單元與事故

一項審理單元實際審查的一次事件

配對增刪，父列更新鎖取自 `claim_review_units`。PK `(review_unit_id, incident_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_unit_id` PK FK | `uuid` | 是 | 審理單元鍵 | 同一申請拆案後精確選用事件 |
| `incident_id` PK FK | `uuid` | 是 | 事件鍵 | 防止由整份送件誤推所有事件 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(incident_id)` → `incidents(incident_id)`

<a id="tbl-affected_parties"></a>

#### `affected_parties`　第三人傷者

第三人責任下的一名受傷者

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `review_unit_id` | uuid | 是 | 審理單元鍵 |
| `incident_party_id` | uuid | 是 | 就醫者及事故 |

<a id="tbl-benefit_due_events"></a>

#### `benefit_due_events`　到期給付基準

一個審理單元依約到期的給付基準

可更新，須比對更新鎖版次。PK `(review_unit_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_unit_id` PK FK | `uuid` | 是 | 審理單元鍵 | 定位不依賴事故的契約給付 |
| `due_on` | `date` | 是 | 約定到期日 | 核對滿期、生存或年金起領資格 |
| `party_id` FK | `uuid` | 是 | 契約對象 | 確定到期條件應查核的人 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一個審理單元依約到期的給付基準，避免以舊資料覆蓋新值 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-claim_unit_assignments"></a>

#### `claim_unit_assignments`　案件承辦單位

一案某項職責自指定時刻起的承辦單位記載

僅新增，保留原紀錄。PK `(claim_id, duty_code, effective_at, recorded_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK FK | `uuid` | 是 | 案件鍵 | 同案收件、審查與核決可由不同單位處理 |
| `duty_code` PK | `text` | 是 | 職責 | 分開受理、理賠與核決的各自流轉 |
| `effective_at` PK | `timestamptz` | 是 | 生效時刻 | 精確區分同日轉派 |
| `recorded_at` PK | `timestamptz` | 是 | 記錄時刻 | 還原當時可見的派案資訊 |
| `unit_id` FK | `uuid` | 否 | 承辦單位 | 明確記下轉派去向，撤派時留空 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(unit_id)` → `organization_units(unit_id)`

<a id="tbl-review_unit_events"></a>

#### `review_unit_events`　審理單元狀態異動

審理單元的一次狀態轉移

僅新增，保留原紀錄。PK `(review_unit_id, event_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_unit_id` PK FK | `uuid` | 是 | 審理單元鍵 | 隔離各自的生命週期 |
| `event_no` PK | `integer` | 是 | 事件序號 | 按提交順序還原狀態 |
| `state_code` | `text` | 是 | 轉入狀態 | 記錄當次處理結果 |
| `occurred_at` | `timestamptz` | 是 | 發生時間 | 核對處理時限 |
| `actor_ref` | `text` | 是 | 執行者 | 追溯轉換責任 |
| `reason` | `text` | 否 | 原因 | 撤回、拒絕、重啟或失敗時說明依據 |
| `reopen_kind` | `text` | 否 | 重開目的 | 重開必填，ADMIN 行政處理或 REASSESS 本金重審 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`

<a id="tbl-review_unit_scopes"></a>

#### `review_unit_scopes`　審理單元限額歸屬

一個審理單元在某額度制度下的歸屬

僅新增，保留原紀錄。PK `(review_unit_id, program_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_unit_id` PK FK | `uuid` | 是 | 審理單元鍵 | 區分同保障的團員與事故 |
| `program_ref` PK FK | `text` | 是 | 制度鍵 | 同一審理單元可同時有個人及家庭上限 |
| `scope_ref` FK | `text` | 是 | 實際範圍 | 每制度只選一組適用帳戶 |
| `evidence_id` FK | `uuid` | 是 | 資格原件 | 證明團體、家庭等集合成員 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(program_ref)` → `limit_programs(program_ref)`
- `(scope_ref)` → `limit_scopes(scope_ref)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-11"></a>

### 11　承保效力與資格

<a id="tbl-coverage_assessments"></a>

#### `coverage_assessments`　承保比對結果

理賠請求項目在一案中的一次篩選結果

僅新增，保留原紀錄。PK `(claim_id, item_id, assessed_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK FK | `uuid` | 是 | 案件鍵 | 同一請求可送多份保單 |
| `item_id` PK FK | `uuid` | 是 | 理賠請求項目 | 未承保仍可保留處理結果 |
| `assessed_at` PK | `timestamptz` | 是 | 評估時間 | 追加更正並取最新結果 |
| `result_code` | `text` | 是 | 比對結論 | 待查、命中、未保、期間外、對象不符或重複 |
| `reviewer_ref` | `text` | 是 | 審理人 | 追溯無審理單元時的判斷 |
| `reason` | `text` | 否 | 說明 | 保留排除理由 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(item_id)` → `submission_items(item_id)`

<a id="tbl-member_eligibility"></a>

#### `member_eligibility`　成員承保資格

一個群體審理單元實際查核的成員資格

可更新，須比對更新鎖版次。PK `(review_unit_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_unit_id` PK FK | `uuid` | 是 | 審理單元鍵 | 限定所適用的契約與保障 |
| `party_id` FK | `uuid` | 是 | 實際成員 | 從未具名群體定位本次受查者 |
| `covered_from` | `date` | 否 | 加保生效日 | 按期間判斷時提供，按事件判斷可空 |
| `covered_until` | `date` | 否 | 退保生效日 | 限制保障終點，尚未退保可空 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一個群體審理單元實際查核的成員資格，避免以舊資料覆蓋新值 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-member_eligibility_evidence"></a>

#### `member_eligibility_evidence`　成員資格憑據

一筆成員資格引用的一份憑據

僅新增，保留原紀錄。PK `(review_unit_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_unit_id` PK FK | `uuid` | 是 | 審理單元鍵 | 確認受查成員與適用保障 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 該成員的投保或資格證明 |

- `(review_unit_id)` → `member_eligibility(review_unit_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-12"></a>

### 12　補件與給付期限

<a id="tbl-document_requirements"></a>

#### `document_requirements`　理賠應備文件

理賠應備文件，審理單元的一項文件要求

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `requirement_id` | uuid | 是 | 追溯同一項要求 |
| `review_unit_id` | uuid | 是 | 審理單元鍵 |
| `requirement_ref` | text | 是 | 在審理單元內識別需求與補件輪次 |
| `requested_at` | timestamptz | 是 | 確定本次補件何時提出 |

<a id="tbl-requirement_assessments"></a>

#### `requirement_assessments`　文件需求審查

單項文件需求的一次判斷

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `finding_id` | uuid | 是 | 串接該次文件判斷的依據 |
| `requirement_id` | uuid | 是 | 追溯同一項要求 |
| `assessed_at` | timestamptz | 是 | 按時間取得當時有效認定 |
| `result_code` | text | 是 | 欠缺、滿足、替代或免附 |
| `reviewer_ref` | text | 是 | 誰處理這次審查 |

<a id="tbl-requirement_evidence"></a>

#### `requirement_evidence`　文件審查憑據

滿足、替代或免附的憑據

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `finding_id` | uuid | 是 | 串接該次文件判斷的依據 |
| `evidence_id` | uuid | 是 | 連回不可變原件或判斷紀錄 |

<a id="tbl-completeness_assessments"></a>

#### `completeness_assessments`　文件齊備認定

理賠文件齊備認定，一個審理單元的一次判斷

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `completeness_id` | uuid | 是 | 固定期限引用的齊備快照 |
| `review_unit_id` | uuid | 是 | 審理單元鍵 |
| `assessed_at` | timestamptz | 是 | 按時間取得當時有效認定 |
| `complete_on` | date, | 否 | 視為齊備之日，空值表示尚未齊備 |
| `assessor_ref` | text | 是 | 認定人或規則服務 |

<a id="tbl-claim_deadlines"></a>

#### `claim_deadlines`　理賠期限

理賠期限，按文件齊備認定版本區分審查或給付期限

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `deadline_id` | uuid | 是 | 固定計息採用的期限版本 |
| `completeness_id` | uuid | 是 | 固定期限引用的齊備快照 |
| `rule_ref` | text | 是 | 不可變的期限與利率規則版本 |
| `purpose` | text | 是 | 區分審查期限及給付期限 |
| `due_on` | date | 是 | 到期日，可在核定前預警 |
| `starts_on` | date | 是 | 計息或審查逾期起日 |
| `assessed_at` | timestamptz | 是 | 按時間取得當時有效認定 |
| `assessor_ref` | text | 是 | 認定人或規則服務 |

<a id="tbl-deadline_evidence"></a>

#### `deadline_evidence`　期限認定憑據

期限認定採信的一份文件或時點證明

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `deadline_id` | uuid | 是 | 適用的期限版本 |
| `evidence_id` | uuid | 是 | 憑據版本，保留原件來源 |

<a id="dict-13"></a>

### 13　準備金

<a id="tbl-reserve_categories"></a>

#### `reserve_categories`　準備金類別

一種準備金用途

僅新增，保留原紀錄。PK `(category_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `category_code` PK | `text` | 是 | 準備金分類 | 區分修復、醫療、查勘及訴訟等 |
| `cost_type` | `text` | 是 | 成本性質 | 分列賠款與處理費 |

<a id="tbl-claim_reserve_lines"></a>

#### `claim_reserve_lines`　個案賠款準備金明細

個案賠款準備金明細，一個審理單元的一種估列類別

僅新增，保留原紀錄。PK `(reserve_line_id)`　UK `(review_unit_id, category_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `reserve_line_id` PK | `uuid` | 是 | 準備金明細鍵 | 使多次過帳只引用同一分類 |
| `review_unit_id` FK UK | `uuid` | 是 | 審理單元鍵 | 區別不同審理單元的獨立餘額 |
| `category_code` FK UK | `text` | 是 | 成本分類 | 依用途分別估列與沖正 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(category_code)` → `reserve_categories(category_code)`

<a id="tbl-reserve_movements"></a>

#### `reserve_movements`　準備金異動

個案賠款準備金異動，記錄單次提存或釋放

僅新增，保留原紀錄。PK `(posting_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `posting_ref` PK | `text` | 是 | 過帳鍵 | 防止同筆異動重複入帳 |
| `reserve_line_id` FK | `uuid` | 是 | 準備金明細鍵 | 將過帳限定在一個審理單元與用途內 |
| `posted_on` | `date` | 是 | 入帳日 | 還原各結帳日餘額 |
| `delta_amount` | `numeric(22,4)` | 是 | 增減金額 | 區分提列與釋放 |

- `(reserve_line_id)` → `claim_reserve_lines(reserve_line_id)`

<a id="tbl-reserve_reversals"></a>

#### `reserve_reversals`　準備金沖正

原準備金異動與對沖過帳的一對一關聯

僅新增，保留原紀錄。PK `(original_ref)`　UK `(reversing_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `original_ref` PK FK | `text` | 是 | 原過帳鍵 | 避免同一筆遭重複沖正 |
| `reversing_ref` FK UK | `text` | 是 | 對沖過帳鍵 | 定位反向金額所在的實際過帳 |

- `(original_ref)` → `reserve_movements(posting_ref)`
- `(reversing_ref)` → `reserve_movements(posting_ref)`

<a id="dict-14"></a>

### 14　專項查證

<a id="tbl-death_findings"></a>

#### `death_findings`　身故查證

一次死亡事件的一次查證

僅新增，保留原紀錄。PK `(incident_party_id, checked_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 身故當事人 | 定位特定死者及其死亡事件 |
| `checked_at` PK | `timestamptz` | 是 | 查證時點 | 區分通報、確認及日後撤銷 |
| `finding_code` | `text` | 是 | 查證結果 | 分辨未確認、死亡證明、宣告死亡與撤銷 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-death_finding_evidence"></a>

#### `death_finding_evidence`　身故查證憑據

一筆身故查證引用的一份憑據

僅新增，保留原紀錄。PK `(incident_party_id, checked_at, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 身故當事人 | 避免將同一事故不同人的文件混用 |
| `checked_at` PK FK | `timestamptz` | 是 | 查證時點 | 隔離初次通報與後續確認所採用的版本 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 當次查證實際引用的證明或通報 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(incident_party_id, checked_at)` → `death_findings(incident_party_id, checked_at)`

<a id="tbl-functional_findings"></a>

#### `functional_findings`　失能及長照認定

一次失能或照護狀態的事實認定

僅新增，保留原紀錄。PK `(finding_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `finding_id` PK | `uuid` | 是 | 認定鍵 | 同一事件可多次複查或按多項標準判定 |
| `incident_party_id` FK | `uuid` | 是 | 事件鍵 | 取得失能或照護對象 |
| `criterion_ref` | `text` | 是 | 版本化判準 | 區分失能項別、工作能力與照護條件 |
| `result_code` | `text` | 是 | 認定結果 | 記錄等級或是否符合該判準 |
| `effective_on` | `date` | 是 | 狀態生效日 | 界定失能固定或照護起算時點 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-functional_finding_evidence"></a>

#### `functional_finding_evidence`　失能及長照認定憑據

一筆功能認定引用的一份憑據

僅新增，保留原紀錄。PK `(finding_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `finding_id` PK FK | `uuid` | 是 | 認定鍵 | 分開保存各次複評的採信依據 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 判定失能或照護狀態的依據 |

- `(finding_id)` → `functional_findings(finding_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-survival_checks"></a>

#### `survival_checks`　生存查證

一人於一個基準日的一次生存查核

僅新增，保留原紀錄。PK `(check_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `check_id` PK | `uuid` | 是 | 查核鍵 | 同日可有多份查證與更正 |
| `party_id` FK | `uuid` | 是 | 查核對象 | 區分被保險人與年金受領人 |
| `as_of_date` | `date` | 是 | 生存基準日 | 核對滿期、生存金或年金到期條件 |
| `result_code` | `text` | 是 | 查核結論 | 未能證實時禁止視為生存 |

- `(party_id)` → `persons(party_id)`

<a id="tbl-survival_check_evidence"></a>

#### `survival_check_evidence`　生存查證憑據

一筆生存查核引用的一份憑據

僅新增，保留原紀錄。PK `(check_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `check_id` PK FK | `uuid` | 是 | 查核鍵 | 區別不同期次採用的生存證明 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 認定生存狀態的憑據 |

- `(check_id)` → `survival_checks(check_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-15"></a>

### 15　診療及臨床事實

<a id="tbl-medical_encounters"></a>

#### `medical_encounters`　就醫紀錄

一次實際就醫

可更新，須比對更新鎖版次。PK `(encounter_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `encounter_id` PK | `uuid` | 是 | 就醫鍵 | 區分同一事故的多次就醫 |
| `incident_party_id` FK | `uuid` | 是 | 事故鍵 | 定位該次就醫的原因事件 |
| `encounter_type` | `text` | 是 | 就醫類別 | 分辨住院、急診、門診或其他情境 |
| `facility_ref` | `text` | 否 | 院所參照 | 需核實院所資格時連到院所名錄 |
| `started_on` | `date` | 是 | 就醫起日 | 判斷起算日 |
| `ended_on` | `date` | 否 | 就醫迄日 | 計算已結束的期間，在院或待證時留空 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次實際就醫，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-ward_segments"></a>

#### `ward_segments`　病房區段

一次住院內有精確時間證據的一段病房使用

可更新，須比對更新鎖版次。PK `(encounter_id, started_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `encounter_id` PK FK | `uuid` | 是 | 住院鍵 | 限制在同一入院期間內分段 |
| `started_at` PK | `timestamptz` | 是 | 入房時間 | 區分同日多次轉房 |
| `ended_at` | `timestamptz` | 否 | 離房時間 | 界定該類病房適用區間，進行中留空 |
| `ward_code` | `text` | 是 | 病房類別 | 依契約判斷適用費率 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次住院內有精確時間證據的一段病房使用，避免以舊資料覆蓋新值 |

- `(encounter_id)` → `medical_encounters(encounter_id)`

<a id="tbl-item_stays"></a>

#### `item_stays`　請求項目與住院

申請明確指定的一次住院

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, encounter_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 理賠請求項目鍵 | 同一事件可分次請領 |
| `encounter_id` PK FK | `uuid` | 是 | 住院鍵 | 排除同事件內未申請的其他住院 |

- `(item_id)` → `submission_items(item_id)`
- `(encounter_id)` → `medical_encounters(encounter_id)`

<a id="tbl-diagnoses"></a>

#### `diagnoses`　診斷

一名事故關係人的一項確診

僅新增，保留原紀錄。PK `(incident_party_id, diagnosis_code, confirmed_on)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 事故鍵 | 指明診斷屬於哪一事件 |
| `diagnosis_code` PK | `text` | 是 | 診斷碼 | 對照條款承保疾病 |
| `confirmed_on` PK | `date` | 是 | 確診日 | 核對等待期及判定首次確診 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-diagnosis_evidence"></a>

#### `diagnosis_evidence`　診斷憑據

一筆確診紀錄引用的一份憑據

僅新增，保留原紀錄。PK `(incident_party_id, diagnosis_code, confirmed_on, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 事故關係人鍵 | 同一事件可能有多名傷者 |
| `diagnosis_code` PK FK | `text` | 是 | 診斷碼 | 限定文件支持的疾病項目 |
| `confirmed_on` PK FK | `date` | 是 | 確診日 | 區分同一疾病不同日期的診斷 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 支持該項確診的診斷書或檢驗報告 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(incident_party_id, diagnosis_code, confirmed_on)` → `diagnoses(incident_party_id, diagnosis_code, confirmed_on)`

<a id="tbl-diagnosis_versions"></a>

#### `diagnosis_versions`　診斷版本

同一來源診斷的聲明、更正或撤銷版本

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `fact_version_id` | uuid | 是 | 固定當時採信的診斷版本 |
| `fact_ref` | text | 是 | 同一診斷歷次更正共用來源鍵 |
| `incident_party_id` | uuid | 是 | 定位事故關係人 |
| `diagnosis_code` | text | 是 | 回查當時醫療診斷 |
| `confirmed_on` | date | 是 | 定位確診日期 |
| `recorded_at` | timestamptz | 是 | 限制可採用的知悉時點 |
| `state_code` | text | 是 | 區分有效聲明與撤回 |

<a id="tbl-diagnosis_sources"></a>

#### `diagnosis_sources`　診斷版本來源

支持某版診斷的一份原件

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `fact_version_id` | uuid | 是 | 固定當時採信的診斷版本 |
| `evidence_id` | uuid | 是 | 連回不可變原件或判斷紀錄 |

<a id="tbl-procedures"></a>

#### `procedures`　手術及處置

一次實際處置或手術

可更新，須比對更新鎖版次。PK `(procedure_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `procedure_id` PK | `uuid` | 是 | 處置鍵 | 同日同術式可重複實施 |
| `incident_party_id` FK | `uuid` | 是 | 事故鍵 | 連到受術者及事件 |
| `procedure_code` | `text` | 是 | 處置碼 | 查對適用手術給付 |
| `performed_on` | `date` | 是 | 實施日 | 判斷保障期間及同日給付限制 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次實際處置或手術，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-assessments"></a>

#### `assessments`　臨床評估

一次臨床評估

可更新，須比對更新鎖版次。PK `(assessment_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `assessment_id` PK | `uuid` | 是 | 評估鍵 | 同日重測仍需區別 |
| `incident_party_id` FK | `uuid` | 是 | 事故鍵 | 確認被評估人及事件 |
| `assessed_on` | `date` | 是 | 評估日 | 判斷結果適用時點 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次臨床評估，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-assessment_metrics"></a>

#### `assessment_metrics`　量表指標

某版量表的一項指標

僅新增，保留原紀錄。PK `(instrument_code, version_code, metric_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `instrument_code` PK | `text` | 是 | 量表碼 | 辨別採用哪一套量表 |
| `version_code` PK | `text` | 是 | 版次 | 避免不同計分規則混用 |
| `metric_code` PK | `text` | 是 | 指標碼 | 區分各分項與報告總分 |

<a id="tbl-assessment_results"></a>

#### `assessment_results`　量測結果

一次評估的一項量測結果

可更新，須比對更新鎖版次。PK `(assessment_id, instrument_code, version_code, metric_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `assessment_id` PK FK | `uuid` | 是 | 評估鍵 | 同次評估可有多項量測 |
| `instrument_code` PK FK | `text` | 是 | 量表碼 | 同一次評估可使用不同量表 |
| `version_code` PK FK | `text` | 是 | 版次 | 指向當時適用的計分版本 |
| `metric_code` PK FK | `text` | 是 | 指標碼 | 辨認這筆數值對應的量測項目 |
| `measured_value` | `numeric(16,6)` | 是 | 實測數值 | 保留報告所載分數供核定 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次評估的一項量測結果，避免以舊資料覆蓋新值 |

- `(assessment_id)` → `assessments(assessment_id)`
- `(instrument_code, version_code, metric_code)` → `assessment_metrics(instrument_code, version_code, metric_code)`

<a id="dict-16"></a>

### 16　收據與費用歸屬

<a id="tbl-medical_receipts"></a>

#### `medical_receipts`　醫療收據

一張醫療費用憑證

可更新，須比對更新鎖版次。PK `(receipt_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `receipt_ref` PK | `text` | 是 | 憑證鍵 | 跨次申請核對同一張收據 |
| `incident_party_id` FK | `uuid` | 是 | 事故鍵 | 驗證費用屬於哪次事故 |
| `currency_code` | `text` | 是 | 收據幣別 | 界定原始費用的貨幣 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一張醫療費用憑證，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-receipt_lines"></a>

#### `receipt_lines`　收據明細

一張收據的一行費用

可更新，須比對更新鎖版次。PK `(receipt_ref, line_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `receipt_ref` PK FK | `text` | 是 | 憑證鍵 | 重建同一張收據的費用 |
| `line_no` PK | `integer` | 是 | 原件行號 | 同類費用可出現多次 |
| `reported_care_code` | `text` | 否 | 原件就醫分類 | 保留來源申報，跨類別或未標示可留空 |
| `expense_code` | `text` | 是 | 費用碼 | 判斷可賠範圍 |
| `self_paid` | `numeric(22,4)` | 是 | 實付額 | 界定實支實付核算基礎 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一張收據的一行費用，避免以舊資料覆蓋新值 |

- `(receipt_ref)` → `medical_receipts(receipt_ref)`

<a id="tbl-receipt_line_encounters"></a>

#### `receipt_line_encounters`　收據明細與就醫

一行原件費用對應一次就醫

配對增刪，父列更新鎖取自 `receipt_lines`。PK `(receipt_ref, line_no, encounter_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `receipt_ref` PK FK | `text` | 是 | 收據鍵 | 連同原件行號識別費用 |
| `line_no` PK FK | `integer` | 是 | 原件行號 | 避免把同張其他費用一併採用 |
| `encounter_id` PK FK | `uuid` | 是 | 就醫鍵 | 容許一行跨次或同次多行 |

- `(encounter_id)` → `medical_encounters(encounter_id)`
- `(receipt_ref, line_no)` → `receipt_lines(receipt_ref, line_no)`

<a id="tbl-item_receipt_lines"></a>

#### `item_receipt_lines`　請求項目與收據明細

一項申請採用的一行醫療費用

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, receipt_ref, line_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 理賠請求項目鍵 | 同張收據可分別申請住院與門診 |
| `receipt_ref` PK FK | `text` | 是 | 憑證鍵 | 指明原始收據 |
| `line_no` PK FK | `integer` | 是 | 原件行號 | 限制本項採用的費用範圍 |

- `(item_id)` → `submission_items(item_id)`
- `(receipt_ref, line_no)` → `receipt_lines(receipt_ref, line_no)`

<a id="tbl-expense_splits"></a>

#### `expense_splits`　費用分攤

一筆原件費用歸屬某次就醫的分項

僅新增，保留原紀錄。PK `(receipt_ref, line_no, encounter_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `receipt_ref` PK FK | `text` | 是 | 原收據鍵 | 追溯原件 |
| `line_no` PK FK | `integer` | 是 | 行號 | 分攤總和不得超出原行 |
| `encounter_id` PK FK | `uuid` | 是 | 就醫鍵 | 指定本次費用歸屬 |
| `amount` | `numeric(22,4)` | 是 | 原幣金額 | 部分申請時保留分項依據 |

- `(receipt_ref, line_no, encounter_id)` → `receipt_line_encounters(receipt_ref, line_no, encounter_id)`

<a id="dict-17"></a>

### 17　損失與責任

<a id="tbl-losses"></a>

#### `losses`　損失

一名事故關係人主張的一項損失

可更新，須比對更新鎖版次。PK `(loss_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `loss_id` PK | `uuid` | 是 | 損失鍵 | 同人同物同類損失可分多項查勘 |
| `incident_party_id` FK | `uuid` | 是 | 受損當事人 | 串聯同次事故的自然人或組織 |
| `object_id` FK | `uuid` | 否 | 受損財物 | 財損必填，人傷或純經濟損失可無實體標的 |
| `loss_kind` | `text` | 是 | 損失種類 | 區分財物損害、人傷與其他經濟損失 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一名事故關係人主張的一項損失，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`
- `(object_id)` → `risk_objects(object_id)`

<a id="tbl-item_losses"></a>

#### `item_losses`　請求項目與損失

一項給付請求涉及的一項損失

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, loss_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 項目鍵 | 同份送件可分人傷及財損提出 |
| `loss_id` PK FK | `uuid` | 是 | 損失鍵 | 同一損失可涉及多種保障 |

- `(item_id)` → `submission_items(item_id)`
- `(loss_id)` → `losses(loss_id)`

<a id="tbl-review_unit_losses"></a>

#### `review_unit_losses`　審理單元與損失

一個審理單元審查的一項損失

配對增刪，父列更新鎖取自 `claim_review_units`。PK `(review_unit_id, loss_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_unit_id` PK FK | `uuid` | 是 | 審理單元鍵 | 一案內不同保障分別審定 |
| `loss_id` PK FK | `uuid` | 是 | 損失鍵 | 只載入該項審理單元涵蓋的損害 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(loss_id)` → `losses(loss_id)`

<a id="tbl-loss_assessment_evidence"></a>

#### `loss_assessment_evidence`　定損憑據

一筆定損項目引用的一份憑據

僅新增，保留原紀錄。PK `(decision_id, loss_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 區別原理賠決定與重估所見憑據 |
| `loss_id` PK FK | `uuid` | 是 | 損失鍵 | 區分同案不同標的之估價與照片 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 該次定損採用的查勘報告、照片或發票 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(decision_id, loss_id)` → `decision_losses(decision_id, loss_id)`

<a id="tbl-liability_shares"></a>

#### `liability_shares`　賠償責任分攤

一次定損對一位責任方的認定

僅新增，保留原紀錄。PK `(decision_id, loss_id, party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 對應該次裁決 |
| `loss_id` PK FK | `uuid` | 是 | 損失鍵 | 各項損失的責任分攤可能不同 |
| `party_id` PK FK | `uuid` | 是 | 責任方 | 可為自然人或組織 |
| `share_ratio` | `numeric(16,6)` | 是 | 認定責任比例 | 記錄分攤依據，無法由賠款倒推 |

- `(party_id)` → `parties(party_id)`
- `(decision_id, loss_id)` → `decision_losses(decision_id, loss_id)`

<a id="dict-18"></a>

### 18　給付要件認定

<a id="tbl-assessment_cases"></a>

#### `assessment_cases`　給付要件認定標的

僅新增。PK `(assessment_case_id)`

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `assessment_case_id` | uuid | 是 | 跨次認定共用的標的鍵 |
| `review_unit_id` | uuid | 是 | 限定同一給付及事由 |
| `criterion_ref` | text | 是 | 固定適用判準版本 |
| `assessment_ref` | text | 是 | 區別同判準下不同病灶、部位或評估對象 |

<a id="tbl-benefit_eligibility_assessments"></a>

#### `benefit_eligibility_assessments`　保險給付要件認定

僅新增。PK `(determination_id)`

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `determination_id` | uuid | 是 | 區分同日甚至同時的判斷 |
| `assessment_case_id` | uuid | 是 | 回查標的及判準 |
| `effective_on` | date | 是 | 此次結果適用起日，可與初次確診日不同 |
| `result_code` | text | 是 | 由判準結果字典限定的本次結論 |
| `assessed_at` | timestamptz | 是 | 記錄何時作成判斷，控制理算可知範圍 |
| `assessor_ref` | text | 是 | 追溯審查者或規則引擎 |

<a id="tbl-assessment_relations"></a>

#### `assessment_relations`　認定前後關係

僅新增。PK `(previous_id,replacement_id)`

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `previous_id` | uuid | 是 | 原認定鍵，保留歷史依據 |
| `replacement_id` | uuid | 是 | 後次認定鍵，關係類型決定是否推翻原認定 |
| `relation_type` | text | 是 | 區分演變、更正、維持、撤銷、重評及比較 |
| `reason` | text | 是 | 說明判斷變更或比較理由 |

<a id="tbl-assessment_evidence"></a>

#### `assessment_evidence`　給付要件認定憑據

認定引用的一份來源

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `determination_id` | uuid | 是 | 引用認定版本 |
| `evidence_id` | uuid | 是 | 憑據版本，保留原件來源 |

<a id="tbl-assessment_diagnoses"></a>

#### `assessment_diagnoses`　採信診斷

給付要件認定採信的一個診斷版本

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `determination_id` | uuid | 是 | 引用條款認定 |
| `fact_version_id` | uuid | 是 | 固定當時採信的診斷版本 |

<a id="tbl-assessment_procedures"></a>

#### `assessment_procedures`　採信手術

認定採用的一次手術

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `determination_id` | uuid | 是 | 引用認定版本 |
| `procedure_id` | uuid | 是 | 區分同次事故多次手術 |

<a id="tbl-assessment_observations"></a>

#### `assessment_observations`　採信量測

給付要件認定引用的一筆量測

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `determination_id` | uuid | 是 | 引用認定版本 |
| `assessment_id` | uuid | 是 | 原量測紀錄 |
| `instrument_code` | text | 是 | 量表 |
| `version_code` | text | 是 | 量表版本 |
| `metric_code` | text | 是 | 量測項目 |

<a id="dict-19"></a>

### 19　理算基準與採信

<a id="tbl-claim_calculations"></a>

#### `claim_calculations`　理賠理算

理賠理算，一個審理單元的一次試算或正式理算

僅新增，保留原紀錄。PK `(run_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK | `uuid` | 是 | 理算版本鍵 | 重算另建並保留舊結果 |
| `review_unit_id` FK | `uuid` | 是 | 審理單元鍵 | 核對適用保障及理賠幣別 |
| `rule_version_id` FK | `uuid` | 是 | 規則版本鍵 | 定位此次使用的規則包 |
| `basis_on` | `date` | 是 | 規則適用基準日 | 明示選版基準，可能採復效或到期日 |
| `knowledge_at` | `timestamptz` | 是 | 資料截止時點 | 支援依歷史認知重算 |
| `calculated_at` | `timestamptz` | 是 | 實算時點 | 區分事後重演與當時執行 |
| `snapshot_id` FK | `uuid` | 是 | 不可變採用事實包 | 還原當時實際日期、資料內容、選項與外部版本 |
| `prepared_by` | `text` | 是 | 經辦人 | 驗證與覆核人員分工 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(rule_version_id)` → `calculation_rule_versions(rule_version_id)`
- `(snapshot_id)` → `evidence_records(evidence_id)`

<a id="tbl-run_basis_dates"></a>

#### `run_basis_dates`　理算基準日

本次理算採用的一個具名判斷日

僅新增，保留原紀錄。PK `(run_id, purpose, basis_on)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 同一審理單元可因更正重算 |
| `purpose` PK | `text` | 是 | 用途 | 保障、團險及其他非額度判斷 |
| `basis_on` PK | `date` | 是 | 日期 | 同一用途允許多個歸屬日 |
| `evidence_id` FK | `uuid` | 是 | 日期依據 | 核對當時可取得的事實 |

- `(run_id)` → `claim_calculations(run_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-run_terms"></a>

#### `run_terms`　修改條款判斷

理算對一個修改條款的判斷

僅新增，保留原紀錄。PK `(run_id, modifier_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 凍結採用時點 |
| `modifier_id` PK FK | `uuid` | 是 | 條款鍵 | 逐條核對適用關係 |
| `result_code` | `text` | 是 | 結論 | 區別採用及排除 |
| `reason` | `text` | 否 | 取捨原因 | 記錄停效或優先條款 |

- `(run_id)` → `claim_calculations(run_id)`
- `(modifier_id)` → `policy_coverages(coverage_id)`

<a id="tbl-run_group_basis"></a>

#### `run_group_basis`　團險理算依據

一次團險理算採用的成員及單位依據

僅新增，保留原紀錄。PK `(run_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 由理算取得審理單元、基準日與資料截止時間 |
| `assignment_id` FK | `uuid` | 是 | 任職版本鍵 | 明確指定兼任時採用的單位 |
| `enrollment_id` FK | `uuid` | 是 | 加保版本鍵 | 鎖定本人或眷屬的保障期間 |

- `(run_id)` → `claim_calculations(run_id)`
- `(assignment_id)` → `party_assignments(assignment_id)`
- `(enrollment_id)` → `group_enrollments(enrollment_id)`

<a id="tbl-run_identities"></a>

#### `run_identities`　理算採用身分查證

理算採用的身分查證裁定

僅新增，保留原紀錄。PK `(run_id, identity_entry_id, reviewed_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 排除他次採用的不同結果 |
| `identity_entry_id` PK FK | `uuid` | 是 | 申報鍵 | 定位身分查證來源 |
| `reviewed_at` PK FK | `timestamptz` | 是 | 裁定時間 | 鎖定同號覆核版本 |

- `(run_id)` → `claim_calculations(run_id)`
- `(identity_entry_id, reviewed_at)` → `identity_reviews(identity_entry_id, reviewed_at)`

<a id="tbl-run_incidents"></a>

#### `run_incidents`　理算採用事故

一次理算引用的事件認定

僅新增，保留原紀錄。PK `(run_id, revision_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 重算可採不同版本 |
| `revision_id` PK FK | `uuid` | 是 | 事件認定鍵 | 日後更正不改當時採用的日期 |

- `(run_id)` → `claim_calculations(run_id)`
- `(revision_id)` → `incident_revisions(revision_id)`

<a id="tbl-run_evidence"></a>

#### `run_evidence`　理算憑據

一次理算使用的一份輸入原件

僅新增，保留原紀錄。PK `(run_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 保留各次計算使用的憑據集合 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 定位當時原件版本 |

- `(run_id)` → `claim_calculations(run_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-run_assessments"></a>

#### `run_assessments`　理算採信認定

僅新增。PK `(run_id,determination_id)`

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `basis_role` | text | 是 | 區分本次、前次、基準與比較 |
| `run_id` | uuid | 是 | 定位本次理算 |
| `determination_id` | uuid | 是 | 固定理算實際採用的認定 |

<a id="dict-20"></a>

### 20　理算與前項給付

<a id="tbl-calculation_inputs"></a>

#### `calculation_inputs`　理算輸入

一次理算的一個具名輸入值

僅新增，保留原紀錄。PK `(run_id, input_code, item_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 與歷次重算隔離 |
| `input_code` PK | `text` | 是 | 輸入項目 | 由規則定義日數、費率、限額或資格等語意與單位 |
| `item_no` PK | `integer` | 是 | 同項次序 | 容納多次住院或多筆費用 |
| `number_value` | `numeric(28,10)` | 否 | 數值 | 保存當次實際採用的精度 |
| `code_value` | `text` | 否 | 類別值 | 記錄核定等級或資格類別 |

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-input_evidence"></a>

#### `input_evidence`　理算輸入憑據

逐項理算輸入的來源

僅新增，保留原紀錄。PK `(run_id, input_code, item_no, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 定位輸入集合 |
| `input_code` PK FK | `text` | 是 | 輸入碼 | 辨別工作能力、日數或其他輸入 |
| `item_no` PK FK | `integer` | 是 | 次序 | 同一輸入可有多筆 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 同值可由多份原件佐證 |

- `(run_id, input_code, item_no)` → `calculation_inputs(run_id, input_code, item_no)`
- `(run_id, evidence_id)` → `run_evidence(run_id, evidence_id)`

<a id="tbl-calculation_items"></a>

#### `calculation_items`　理算明細

理算明細，一筆有正負號的給付或扣減

僅新增，保留原紀錄。PK `(run_id, line_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 限定該次計算 |
| `line_no` PK | `integer` | 是 | 步驟序號 | 保留規則執行順序 |
| `component_code` | `text` | 是 | 金額項目 | 辨識日額、加成、自負額及限額扣減 |
| `amount` | `numeric(22,4)` | 是 | 理賠幣增減額 | 重現步驟的取整結果 |

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-calculation_prior_awards"></a>

#### `calculation_prior_awards`　理算引用的其他項目核定

僅新增。PK `(run_id,source_decision_id)`

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `run_id` | uuid | 是 | 需核對其他給付的理算 |
| `source_decision_id` | uuid | 是 | 固定其他項目已封存的核定版本 |
| `line_no` | integer | 否 | 有扣抵時追到負額理算行，純比較時留空 |

<a id="tbl-calculation_adjustments"></a>

#### `calculation_adjustments`　理算調整

一次理算的一筆人工修正

僅新增，保留原紀錄。PK `(run_id, adjustment_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 限定人工修正適用的計算 |
| `adjustment_no` PK | `integer` | 是 | 調整序號 | 同次理算可多次調整 |
| `delta_amount` | `numeric(22,4)` | 是 | 理賠幣差額 | 保留規則原值並另計修正 |
| `reason` | `text` | 是 | 修正理由 | 辨明偏離規則的原因 |
| `actor_ref` | `text` | 是 | 經辦人 | 核對人工調整授權 |

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-run_expenses"></a>

#### `run_expenses`　理算認列費用

某次理算採用的費用

僅新增，保留原紀錄。PK `(run_id, receipt_ref, line_no, encounter_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 區別不同給付與改判 |
| `receipt_ref` PK FK | `text` | 是 | 收據鍵 | 追溯同一費用跨案使用 |
| `line_no` PK FK | `integer` | 是 | 行號 | 一筆原始費用僅計一次 |
| `encounter_id` PK FK | `uuid` | 是 | 就醫鍵 | 識別跨次收據的實際歸屬 |
| `recognized` | `numeric(22,4)` | 是 | 認列原幣 | 核對分項可採用額 |

- `(run_id)` → `claim_calculations(run_id)`
- `(receipt_ref, line_no, encounter_id)` → `expense_splits(receipt_ref, line_no, encounter_id)`

<a id="tbl-benefit_eligibility_periods"></a>

#### `benefit_eligibility_periods`　持續給付資格期間

一次理算所採用的一段持續給付資格

僅新增，保留原紀錄。PK `(run_id, valid_from)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 定位採認的時點、證據與規則 |
| `valid_from` PK | `date` | 是 | 資格起日 | 區分同案多段停復付 |
| `valid_until` | `date` | 否 | 資格迄日不含 | 限定本段效力，未結束留空 |
| `state_code` | `text` | 是 | 資格結果 | 辨別全額、部分或停付 |

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-run_limits"></a>

#### `run_limits`　理算限額用量

一次理算決定的額度應占用量

僅新增，保留原紀錄。PK `(run_id, account_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 凍結核定前的額度依據 |
| `account_ref` PK FK | `text` | 是 | 帳戶鍵 | 每項上限各自處理 |
| `target_usage` | `numeric(22,4)` | 是 | 本版絕對占用量 | 前後版逐帳戶比對，跨期自動得出應移轉量 |
| `basis_ref` | `text` | 是 | 計算依據 | 含零耗用也須有可重演憑據 |

- `(run_id)` → `claim_calculations(run_id)`
- `(account_ref)` → `limit_accounts(account_ref)`

<a id="tbl-limit_bases"></a>

#### `limit_bases`　限額分攤依據

每項限額計畫適用的一筆來源分攤

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `run_id` | uuid | 是 | 理算版本鍵 |
| `program_ref` | text | 是 | 適用限額計畫 |
| `basis_on` | date | 是 | 決定帳戶期間 |
| `evidence_id` | uuid | 是 | 憑據版本，保留原件來源 |
| `source_line` | text | 是 | 來源內明細識別 |
| `usage_qty` | numeric(22,4) | 是 | 該明細按規則認列的用量 |

<a id="dict-21"></a>

### 21　覆核與例外

<a id="tbl-review_candidates"></a>

#### `review_candidates`　候選手術

依事實清冊獨立列出的一項候選手術

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `claim_id` | uuid | 是 | 所屬案件 |
| `coverage_id` | uuid | 是 | 承保項目鍵 |
| `benefit_ref` | text | 是 | 保障內給付項次 |
| `procedure_id` | uuid | 是 | 待審手術 |
| `evidence_id` | uuid | 是 | 憑據版本，保留原件來源 |

<a id="tbl-candidate_results"></a>

#### `candidate_results`　候選手術處理結果

候選手術的一次排除或歸入紀錄

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `claim_id` | uuid | 是 | 候選手術所屬案件 |
| `coverage_id` | uuid | 是 | 承保項目鍵 |
| `benefit_ref` | text | 是 | 保障內的項目 |
| `procedure_id` | uuid | 是 | 定位原手術紀錄 |
| `review_unit_id` | uuid, | 否 | 審理單元鍵 |
| `reason` | text | 否 | 說明例外、取代或排除原因 |
| `reviewed_at` | timestamptz | 是 | 區分重審並還原當時處理結果 |
| `reviewer_ref` | text | 是 | 誰處理這次審查 |

<a id="tbl-run_reviews"></a>

#### `run_reviews`　理算覆核

一次理算的審查及授權歷程

僅新增，保留原紀錄。PK `(run_id, step_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `run_id` PK FK | `uuid` | 是 | 理算版本鍵 | 不同給付及重算分別授權 |
| `step_no` PK | `integer` | 是 | 順序 | 退回後可重新送審 |
| `stage_code` | `text` | 是 | 關卡 | 識別醫務、主管與高額審查 |
| `actor_ref` | `text` | 是 | 執行人 | 供查核分工 |
| `reviewed_at` | `timestamptz` | 是 | 審查時間 | 驗證在核定之前 |
| `authority_ref` | `text` | 是 | 授權政策版本 | 回查額度及角色限制 |
| `result_code` | `text` | 是 | 結果 | 區分授權及退回 |

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-rule_conclusions"></a>

#### `rule_conclusions`　規則建議結果

每次理算的規則引擎建議

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `run_id` | uuid | 是 | 理算版本鍵 |
| `outcome` | text | 是 | 保存原始建議結果 |
| `evidence_id` | uuid | 是 | 連回不可變原件或判斷紀錄 |

<a id="tbl-decision_exceptions"></a>

#### `decision_exceptions`　例外核准

一筆偏離規則建議的核准

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `run_id` | uuid | 是 | 理算版本鍵 |
| `approved_code` | text | 是 | 經例外授權的最終決定 |
| `authority_ref` | text | 是 | 回查核准人與權限 |
| `reason` | text | 是 | 說明例外、取代或排除原因 |
| `evidence_id` | uuid | 是 | 連回不可變原件或判斷紀錄 |

<a id="dict-22"></a>

### 22　核賠與通知

<a id="tbl-claim_decisions"></a>

#### `claim_decisions`　理賠決定

理賠決定，一個審理單元的一版核賠結果

僅新增，保留原紀錄。PK `(decision_id)`　UK `(run_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK | `uuid` | 是 | 理賠決定鍵 | 讓各項採信依據與給付引用同一版本 |
| `cash_entitlement` | `numeric(22,4)` | 否 | 裁定現金權利總額 | 改判以本次總額與前版相減，純豁免留空、撤銷現金權利填零 |
| `prior_decision_id` FK | `uuid` | 否 | 前次核定鍵 | 串接同一審理單元被取代的裁定，首次留空 |
| `run_id` FK UK | `uuid` | 是 | 理算版本鍵 | 回查該審理單元、輸入及條款版本 |
| `decided_at` | `timestamptz` | 是 | 核定時間 | 區分改判並定位付款依據 |
| `decision_code` | `text` | 是 | 裁定結果 | 區別核給、部分核給和拒賠 |
| `reason` | `text` | 否 | 裁定理由 | 拒賠或部分核給時交代依據 |
| `reviewer_ref` | `text` | 是 | 核定人 | 追溯核賠責任人 |

- `(run_id)` → `claim_calculations(run_id)`
- `(prior_decision_id)` → `claim_decisions(decision_id)`

<a id="tbl-decision_evidence"></a>

#### `decision_evidence`　理賠決定憑據

一筆核定引用的一份憑據

僅新增，保留原紀錄。PK `(decision_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 留存特定核定版本直接引用的證明 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 裁定直接援引的其他憑據 |
| `weight_code` | `text` | 是 | 採信結果 | 同份原件在不同項目可有不同結論 |
| `reason` | `text` | 否 | 取捨原因 | 部分採信或排除時說明 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-decision_deaths"></a>

#### `decision_deaths`　核賠採用身故查證

一次裁定採用的特定身故查證版本

僅新增，保留原紀錄。PK `(decision_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 保留當次身故金裁定依據 |
| `incident_party_id` FK | `uuid` | 是 | 身故當事人 | 同一事故分開核定各人的身故 |
| `checked_at` FK | `timestamptz` | 是 | 查證時點 | 鎖定所採用的查證結論 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(incident_party_id, checked_at)` → `death_findings(incident_party_id, checked_at)`

<a id="tbl-decision_causes"></a>

#### `decision_causes`　核賠採用事故原因

一次核定對一個原因的契約判斷

僅新增，保留原紀錄。PK `(decision_id, incident_id, cause_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 區分各契約或改判對同一原因的認定 |
| `incident_id` PK FK | `uuid` | 是 | 事件鍵 | 與成因碼共同指定事故事實 |
| `cause_code` PK FK | `text` | 是 | 成因碼 | 一案可逐項審查多個原因 |
| `finding_code` | `text` | 是 | 判斷結果 | 辨識近因、促成、排除或不採信 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(incident_id, cause_code)` → `incident_causes(incident_id, cause_code)`

<a id="tbl-decision_findings"></a>

#### `decision_findings`　核賠採用失能與長照認定

一次核定採用的一項失能或長照認定

僅新增，保留原紀錄。PK `(decision_id, finding_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 保留當次適用的判斷版本 |
| `finding_id` PK FK | `uuid` | 是 | 認定鍵 | 區分前次失能與此次加重 |
| `basis_role` | `text` | 是 | 採用方式 | 標明本次依據或既往扣除基準 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(finding_id)` → `functional_findings(finding_id)`

<a id="tbl-decision_survival"></a>

#### `decision_survival`　核賠採用生存查證

一次核定採用的生存查核

僅新增，保留原紀錄。PK `(decision_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 保留核准或拒賠時的生存依據 |
| `check_id` FK | `uuid` | 是 | 查核鍵 | 多次查核只引用本次採信的紀錄 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(check_id)` → `survival_checks(check_id)`

<a id="tbl-decision_losses"></a>

#### `decision_losses`　核定損失

一次核定對一項損失的定損

僅新增，保留原紀錄。PK `(decision_id, loss_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 區分不同保障與改判版本 |
| `loss_id` PK FK | `uuid` | 是 | 損失鍵 | 將核損結果精確指回受損主體與標的 |
| `assessed_amount` | `numeric(22,4)` | 是 | 核損額 | 保留扣除自負額或責任分攤前的理賠幣損失 |
| `liability_mode` | `text` | 否 | 歸責方式 | 分別處理比例與連帶責任 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(loss_id)` → `losses(loss_id)`

<a id="tbl-decision_seals"></a>

#### `decision_seals`　理賠決定封存

理賠決定封存，固定該版決定與採信資料

僅新增，保留原紀錄。PK `(decision_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 每一版只可封存一次 |
| `sealed_at` | `timestamptz` | 是 | 封存時間 | 核對此後不可追加的界線 |

- `(decision_id)` → `claim_decisions(decision_id)`

<a id="tbl-decision_notices"></a>

#### `decision_notices`　理賠決定通知

理賠決定通知，保留對一名對象的通知證明

僅新增，保留原紀錄。PK `(decision_id, recipient_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 重核須重新通知 |
| `recipient_id` PK FK | `uuid` | 是 | 對象 | 同次裁定可有多人 |
| `evidence_id` PK FK | `uuid` | 是 | 送達或豁免證明 | 核對通知義務 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(recipient_id)` → `parties(party_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-limit_movements"></a>

#### `limit_movements`　限額異動

一次核定對某額度的淨異動

僅新增，保留原紀錄。PK `(decision_id, account_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 改判另記差額並防重 |
| `account_ref` PK FK | `text` | 是 | 額度鍵 | 一次核定可同受數個上限約束 |
| `delta_amount` | `numeric(22,4)` | 是 | 依制度單位的有號異動 | 正值耗用、負值釋放、零值明示本次無變動 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(account_ref)` → `limit_accounts(account_ref)`

<a id="dict-23"></a>

### 23　給付權利與義務

<a id="tbl-beneficiary_findings"></a>

#### `beneficiary_findings`　給付權利人認定

一次核定對一位候選權利人的認定

僅新增，保留原紀錄。PK `(decision_id, beneficiary_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 改判時保留各版認定 |
| `beneficiary_id` PK FK | `uuid` | 是 | 候選權利人 | 區別實際有權者與未獲分配者 |
| `basis_code` | `text` | 是 | 取得權利依據 | 辨別指定、法定繼承或本人受領 |
| `result_code` | `text` | 是 | 權利結論 | 保留有權、放棄與失格紀錄 |
| `right_amount` | `numeric(22,4)` | 否 | 本版現金權利本金 | 逐人核對重新分配與追補，非現金或無權留空 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(beneficiary_id)` → `parties(party_id)`

<a id="tbl-beneficiary_finding_evidence"></a>

#### `beneficiary_finding_evidence`　給付權利認定憑據

一筆權利認定引用的一份憑據

僅新增，保留原紀錄。PK `(decision_id, beneficiary_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 理賠決定鍵 | 區分改判前後所採證明 |
| `beneficiary_id` PK FK | `uuid` | 是 | 候選權利人 | 避免在不同繼承人間錯用文件 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 該權利人的指定、身分或放棄證明 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(decision_id, beneficiary_id)` → `beneficiary_findings(decision_id, beneficiary_id)`

<a id="tbl-benefit_obligations"></a>

#### `benefit_obligations`　保險給付義務

保險給付義務，同一審理單元跨版沿用的義務識別

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `obligation_id` | uuid | 是 | 給付義務鍵 |
| `review_unit_id` | uuid | 是 | 審理單元鍵 |
| `obligation_ref` | text | 是 | 審理單元內穩定的業務識別，同日可有多筆 |

<a id="tbl-period_rights"></a>

#### `period_rights`　各版給付權利

本版每位受益人每項義務的完整本金

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `decision_id` | uuid | 是 | 理賠決定鍵 |
| `beneficiary_id` | uuid | 是 | 核對各受益人的權利份額 |
| `obligation_id` | uuid | 是 | 給付義務鍵 |
| `amount` | numeric(22,4) | 是 | 本筆理賠幣金額，用於逐筆平衡 |

<a id="tbl-awarded_benefits"></a>

#### `awarded_benefits`　核定給付內容

核定給付內容，一次理賠決定的一種履行方式

僅新增，保留原紀錄。PK `(benefit_id)`　UK `(decision_id, benefit_kind)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `benefit_id` PK | `uuid` | 是 | 給付鍵 | 連到現金期款或保費豁免 |
| `decision_id` FK UK | `uuid` | 是 | 理賠決定鍵 | 改判時不覆寫舊義務 |
| `benefit_kind` UK | `text` | 是 | 履行方式 | 決定是否產生現金支付 |

- `(decision_id)` → `claim_decisions(decision_id)`

<a id="tbl-premium_waivers"></a>

#### `premium_waivers`　保費豁免

一次核定免繳的一段保費

僅新增，保留原紀錄。PK `(benefit_id, premium_ref, starts_on)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `benefit_id` PK FK | `uuid` | 是 | 給付鍵 | 回查適用保單及豁免條款 |
| `premium_ref` PK | `text` | 是 | 保費項目 | 分辨主約及不同附約的免繳範圍 |
| `starts_on` PK | `date` | 是 | 首個免繳日 | 界定豁免起點 |
| `ends_before` | `date` | 否 | 恢復繳費日 | 限定免繳期間，無預定終點時留空 |

- `(benefit_id)` → `awarded_benefits(benefit_id)`

<a id="tbl-waiver_events"></a>

#### `waiver_events`　豁免狀態異動

一段保費豁免的履行異動

僅新增，保留原紀錄。PK `(benefit_id, premium_ref, starts_on, effective_on)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `benefit_id` PK FK | `uuid` | 是 | 義務鍵 | 追溯原理賠決定 |
| `premium_ref` PK FK | `text` | 是 | 費項 | 同次核定可含不同保費 |
| `starts_on` PK FK | `date` | 是 | 原起日 | 區分原豁免期間 |
| `effective_on` PK | `date` | 是 | 異動生效日 | 還原歷次停免或恢復 |
| `state_code` | `text` | 是 | 履行狀態 | 區分執行、暫停、恢復或撤銷 |
| `evidence_id` FK | `uuid` | 是 | 依據 | 核對保單端履行回報 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(benefit_id, premium_ref, starts_on)` → `premium_waivers(benefit_id, premium_ref, starts_on)`

<a id="tbl-fund_redemptions"></a>

#### `fund_redemptions`　基金贖回

一次核定所採用的一筆投資標的贖回成交

僅新增，保留原紀錄。PK `(trade_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `trade_ref` PK | `text` | 是 | 成交識別 | 避免同筆成交重複列入給付 |
| `decision_id` FK | `uuid` | 是 | 理賠決定鍵 | 歸屬該次投資型給付核算 |
| `fund_ref` | `text` | 是 | 標的鍵 | 區別同一保單內多個基金 |
| `valuation_on` | `date` | 是 | 評價日 | 核對適用價格日期 |
| `units` | `numeric(16,6)` | 是 | 贖回單位 | 核對實際減少的持有部位 |
| `proceeds` | `numeric(22,4)` | 是 | 理賠幣實際淨額 | 反映成交、換匯與費用後的入帳結果 |

- `(decision_id)` → `claim_decisions(decision_id)`

<a id="dict-24"></a>

### 24　分期與分配

<a id="tbl-benefit_installments"></a>

#### `benefit_installments`　保險給付期次

保險給付期次，含一次金的單一期次

僅新增，保留原紀錄。PK `(installment_id)`　UK `(benefit_id, installment_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `installment_id` PK | `uuid` | 是 | 應付鍵 | 同一期可分給多位權利人 |
| `benefit_id` FK UK | `uuid` | 是 | 給付鍵 | 追溯本次現金給付依據 |
| `installment_no` UK | `integer` | 是 | 期次 | 辨別同日到期的不同期款 |
| `due_on` | `date` | 是 | 應付日 | 區分應付與實際付款日 |
| `approved_amount` | `numeric(22,4)` | 是 | 本期核定額 | 核對權利人分配總額及未付義務 |
| `entitlement_on` | `date` | 是 | 給付歸屬日 | 持續給付依歸屬日而非匯款日判斷資格 |
| `obligation_id` | `uuid` | 是 | 給付義務鍵 | 區分同日義務及跨版改判 |

- `(benefit_id)` → `awarded_benefits(benefit_id)`

<a id="tbl-installment_survival"></a>

#### `installment_survival`　期次生存查證

一期付款採用的生存證明

僅新增，保留原紀錄。PK `(installment_id, check_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `installment_id` PK FK | `uuid` | 是 | 應付鍵 | 界定查證適用期次 |
| `check_id` PK FK | `uuid` | 是 | 生存查核 | 按期確認生存年金受領資格 |

- `(installment_id)` → `benefit_installments(installment_id)`
- `(check_id)` → `survival_checks(check_id)`

<a id="tbl-installment_findings"></a>

#### `installment_findings`　期次失能與長照認定

一期付款採用的持續失能或長照認定

僅新增，保留原紀錄。PK `(installment_id, finding_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `installment_id` PK FK | `uuid` | 是 | 應付鍵 | 定位當期查驗結果 |
| `finding_id` PK FK | `uuid` | 是 | 功能認定 | 支持多項照護或工作能力查驗 |

- `(installment_id)` → `benefit_installments(installment_id)`
- `(finding_id)` → `functional_findings(finding_id)`

<a id="tbl-installment_events"></a>

#### `installment_events`　期次付款管制

一期給付的付款管制歷程

僅新增，保留原紀錄。PK `(installment_id, event_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `installment_id` PK FK | `uuid` | 是 | 期款鍵 | 可單獨暫停一期 |
| `event_no` PK | `integer` | 是 | 順序 | 保留停復付次序 |
| `state_code` | `text` | 是 | 管制結果 | 暫停、恢復或取消 |
| `evidence_id` FK | `uuid` | 是 | 依據 | 查核復工或撤銷事由 |

- `(installment_id)` → `benefit_installments(installment_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-benefit_allocations"></a>

#### `benefit_allocations`　給付權利人分配明細

給付權利人分配明細，一期給付中一位權利人的應得本金

僅新增，保留原紀錄。PK `(allocation_id)`　UK `(installment_id, beneficiary_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `allocation_id` PK | `uuid` | 是 | 權利人分配鍵 | 供扣款及分次支付引用 |
| `installment_id` FK UK | `uuid` | 是 | 應付鍵 | 按期確認權利分配 |
| `beneficiary_id` FK UK | `uuid` | 是 | 權利人 | 辨別保險金歸屬與代收 |
| `principal` | `numeric(22,4)` | 是 | 分得本金 | 保存實際分配及尾差 |

- `(installment_id)` → `benefit_installments(installment_id)`
- `(beneficiary_id)` → `parties(party_id)`

<a id="tbl-settlement_adjustments"></a>

#### `settlement_adjustments`　給付結算調整

給付結算調整，一筆本金修正、利息、扣繳或抵銷

僅新增，保留原紀錄。PK `(allocation_id, adjustment_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `allocation_id` PK FK | `uuid` | 是 | 權利人分配鍵 | 確定款項歸屬的權利人 |
| `adjustment_ref` PK | `text` | 是 | 結算明細鍵 | 同一分配內定位多筆同類加減款及計算憑據 |
| `adjustment_code` | `text` | 是 | 加減款類別 | 區分利息、稅費及抵銷等 |
| `amount` | `numeric(22,4)` | 是 | 有號金額 | 加款為正、扣款為負，據以計算應付 |

- `(allocation_id)` → `benefit_allocations(allocation_id)`

<a id="dict-25"></a>

### 25　遲延利息

<a id="tbl-late_interest_calculations"></a>

#### `late_interest_calculations`　遲延利息理算

遲延利息理算，一筆分配截至指定日的累計試算

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `calculation_id` | uuid | 是 | 追蹤獨立試算與核定 |
| `deadline_id` | uuid | 是 | 固定計息採用的期限版本 |
| `allocation_id` | uuid | 是 | 權利人分配鍵 |
| `until_on` | date | 是 | 試算截止日，不含當日 |
| `calculated_at` | timestamptz | 是 | 固定試算知悉時點 |
| `evidence_id` | uuid | 是 | 連回不可變原件或判斷紀錄 |

<a id="tbl-interest_suspensions"></a>

#### `interest_suspensions`　停計期間

本次試算的一段停計期間

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `calculation_id` | uuid | 是 | 計息試算版本 |
| `from_on` | date | 是 | 區間首日含當日 |
| `until_on` | date | 是 | 區間終點不含當日 |
| `reason_code` | text | 是 | 停計依據 |
| `evidence_id` | uuid | 是 | 憑據版本，保留原件來源 |

<a id="tbl-interest_segments"></a>

#### `interest_segments`　計息區段

一段本金及年利率均固定的計息明細

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `calculation_id` | uuid | 是 | 計息試算版本 |
| `from_on` | date | 是 | 區間首日含當日 |
| `until_on` | date | 是 | 區間終點不含當日 |
| `principal` | numeric(22,4) | 是 | 該段未付計息本金 |
| `annual_rate` | numeric(18,12) | 是 | 年利率比例值如0.05 |
| `amount` | numeric(22,4) | 是 | 規則捨入後的本段利息 |

<a id="tbl-late_interest_decisions"></a>

#### `late_interest_decisions`　遲延利息核定

遲延利息核定，採用一次試算的獨立決定

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `calculation_id` | uuid | 是 | 計息試算版本 |
| `decided_at` | timestamptz | 是 | 核定先後順序 |
| `reviewer_ref` | text | 是 | 核定人員 |
| `amount` | numeric(22,4) | 是 | 核定後累計應計利息 |
| `reason` | text | 否 | 調整或否決時必填 |
| `authorization_ref` | text | 否 | 有差額才連結入帳授權 |

<a id="dict-26"></a>

### 26　付款與退匯

<a id="tbl-settlement_authorizations"></a>

#### `settlement_authorizations`　結算調整授權

一次分配的已授權非本金加減款

僅新增，保留原紀錄。PK `(authorization_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `authorization_ref` PK | `text` | 是 | 授權交易鍵 | 避免重用同一次授權 |
| `allocation_id` FK | `uuid` | 是 | 權利人分配鍵 | 不能挪用到其他人 |
| `adjustment_code` | `text` | 是 | 項目 | 區分利息、稅費與抵銷 |
| `amount` | `numeric(22,4)` | 是 | 核准有號額 | 限制方向與實際入帳額 |
| `approver_ref` | `text` | 是 | 授權人 | 由外部授權政策核實 |
| `evidence_id` FK | `uuid` | 是 | 計算證明 | 回查法源、利率及排除期間 |
| `accrual_from` | `date` | 否 | 起息日 | 利息適用區間首日 |
| `accrual_until` | `date` | 否 | 止息首日 | 不含當日 |

- `(allocation_id)` → `benefit_allocations(allocation_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-fx_confirmations"></a>

#### `fx_confirmations`　匯率確認

一筆跨幣指令採用的換匯結果

僅新增，保留原紀錄。PK `(instruction_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `instruction_id` PK FK | `uuid` | 是 | 指令鍵 | 僅跨幣須提供 |
| `rate` | `numeric(16,6)` | 是 | 匯率 | 一單位理賠幣換得的實付幣 |
| `rounding_scale` | `integer` | 是 | 小數位 | 重算換匯尾差 |
| `evidence_id` FK | `uuid` | 是 | 匯兌證明 | 查核報價與成交 |

- `(instruction_id)` → `payment_instructions(instruction_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-payment_instructions"></a>

#### `payment_instructions`　付款指示

付款指示，送交支付端的一筆指令

僅新增，保留原紀錄。PK `(instruction_id)`　UK `(idempotency_key)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `instruction_id` PK | `uuid` | 是 | 指令鍵 | 在尚無銀行交易時即可追蹤 |
| `idempotency_key` UK | `text` | 是 | 冪等鍵 | 重送同一業務指令不重複出款 |
| `payee_id` FK | `uuid` | 是 | 指定收款人 | 與實際入帳對象核對 |
| `currency_code` | `text` | 是 | 指令幣別 | 核對跨幣支付 |
| `requested_amount` | `numeric(22,4)` | 是 | 指令金額 | 比較銀行回報與送出金額 |

- `(payee_id)` → `parties(party_id)`

<a id="tbl-instruction_lines"></a>

#### `instruction_lines`　付款指示明細

一筆指令預定沖銷的一筆分配

僅新增，保留原紀錄。PK `(instruction_id, allocation_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `instruction_id` PK FK | `uuid` | 是 | 指令鍵 | 付款前辨認已送出的請求 |
| `allocation_id` PK FK | `uuid` | 是 | 權利人分配鍵 | 避免其他交易重複指派同一資金 |
| `reserved_amount` | `numeric(22,4)` | 是 | 理賠幣占用額 | 計算尚可安排的支付 |
| `interest_amount` | `numeric(22,4)` | 是 | 預占中的利息部分 | 決定實付本金，純本金填零 |

- `(instruction_id)` → `payment_instructions(instruction_id)`
- `(allocation_id)` → `benefit_allocations(allocation_id)`

<a id="tbl-payment_events"></a>

#### `payment_events`　付款狀態異動

支付指令的一次狀態轉移

僅新增，保留原紀錄。PK `(instruction_id, event_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `instruction_id` PK FK | `uuid` | 是 | 管理對象 | 隔離各自的生命週期 |
| `event_no` PK | `integer` | 是 | 事件序號 | 按提交順序還原狀態 |
| `state_code` | `text` | 是 | 轉入狀態 | 記錄當次處理結果 |
| `occurred_at` | `timestamptz` | 是 | 發生時間 | 核對處理時限 |
| `actor_ref` | `text` | 是 | 執行者 | 追溯轉換責任 |
| `reason` | `text` | 否 | 原因 | 撤回、拒絕、重啟或失敗時說明依據 |

- `(instruction_id)` → `payment_instructions(instruction_id)`

<a id="tbl-payouts"></a>

#### `payouts`　實際付款

一筆實際完成的撥款

僅新增，保留原紀錄。PK `(payment_ref)`　UK `(instruction_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `payment_ref` PK | `text` | 是 | 支付交易鍵 | 回查支付指令並防止重複記帳 |
| `instruction_id` FK UK | `uuid` | 是 | 支付指令 | 一筆指令至多一次成功入帳 |
| `payee_id` FK | `uuid` | 是 | 實收人 | 識別代理或法定代收人 |
| `paid_on` | `date` | 是 | 實付日 | 核對銀行交易時點 |
| `currency_code` | `text` | 是 | 實付幣別 | 辨識跨幣別支付 |
| `paid_amount` | `numeric(22,4)` | 是 | 實付總額 | 保存支付端獨立回報的入帳結果供對帳 |

- `(instruction_id)` → `payment_instructions(instruction_id)`
- `(payee_id)` → `parties(party_id)`

<a id="tbl-payout_lines"></a>

#### `payout_lines`　實付明細

一筆支付沖銷一筆受益分配的部分

僅新增，保留原紀錄。PK `(payment_ref, allocation_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `payment_ref` PK FK | `text` | 是 | 支付鍵 | 支持合併撥款 |
| `allocation_id` PK FK | `uuid` | 是 | 權利人分配鍵 | 支持同一分配分次支付 |
| `settled_amount` | `numeric(22,4)` | 是 | 理賠幣沖銷額 | 計算該分配尚欠金額 |

- `(payment_ref)` → `payouts(payment_ref)`
- `(allocation_id)` → `benefit_allocations(allocation_id)`

<a id="tbl-payout_reversals"></a>

#### `payout_reversals`　付款沖正

一筆成功支付的全額退匯或沖正

僅新增，保留原紀錄。PK `(payment_ref)`　UK `(reversal_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `payment_ref` PK FK | `text` | 是 | 原支付鍵 | 同一筆只容許一次全額沖正 |
| `reversal_ref` UK | `text` | 是 | 退匯交易鍵 | 防止銀行回報重複入帳 |
| `reversed_on` | `date` | 是 | 沖正入帳日 | 重建各日已付淨額 |
| `reason` | `text` | 是 | 原因 | 追查退匯或錯付 |

- `(payment_ref)` → `payouts(payment_ref)`

<a id="tbl-interest_returns"></a>

#### `interest_returns`　溢付利息收回

實際收回的一筆溢付利息

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `receipt_ref` | text | 是 | 識別退回的利息交易，防重送 |
| `allocation_id` | uuid | 是 | 權利人分配鍵 |
| `received_on` | date | 是 | 收回入帳日 |
| `amount` | numeric(22,4) | 是 | 本筆理賠幣金額，用於逐筆平衡 |

<a id="dict-27"></a>

### 27　追收與抵銷

<a id="tbl-claim_recoveries"></a>

#### `claim_recoveries`　理賠回收

理賠回收，一個審理單元下的一筆應收權利

僅新增，保留原紀錄。PK `(recovery_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `recovery_id` PK | `uuid` | 是 | 理賠回收鍵 | 容許分次回收 |
| `review_unit_id` FK | `uuid` | 是 | 審理單元鍵 | 歸屬該保障與理賠幣別 |
| `recovery_kind` | `text` | 是 | 回收類別 | 區分溢付追收、保險代位求償、殘值回收與再保攤回 |
| `counterparty_id` FK | `uuid` | 是 | 相對人 | 定位返還或分攤義務人 |
| `basis_ref` | `text` | 是 | 權源參照 | 核對原溢付、處分或分保契約 |
| `expected_amount` | `numeric(22,4)` | 是 | 應收本金 | 區分預估可收與實收 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(counterparty_id)` → `parties(party_id)`

<a id="tbl-decision_recoveries"></a>

#### `decision_recoveries`　改判追收

一筆溢付應收的改判依據

僅新增，保留原紀錄。PK `(recovery_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `recovery_id` PK FK | `uuid` | 是 | 應收鍵 | 追查返還人、金額及分次實收 |
| `decision_id` FK | `uuid` | 是 | 理賠決定鍵 | 一項改判可向多人追收 |

- `(recovery_id)` → `claim_recoveries(recovery_id)`
- `(decision_id)` → `claim_decisions(decision_id)`

<a id="tbl-recovery_sources"></a>

#### `recovery_sources`　追收來源

溢付追收所依據的原實付部分

僅新增，保留原紀錄。PK `(recovery_id, payment_ref, allocation_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `recovery_id` PK FK | `uuid` | 是 | 應收鍵 | 一筆追收可涉及多次實付 |
| `payment_ref` PK FK | `text` | 是 | 支付鍵 | 排除未付或已沖正款 |
| `allocation_id` PK FK | `uuid` | 是 | 權利人分配鍵 | 分別追查每位權利人 |
| `amount` | `numeric(22,4)` | 是 | 歸屬本金 | 防止重複追收 |

- `(recovery_id)` → `claim_recoveries(recovery_id)`
- `(payment_ref, allocation_id)` → `payout_lines(payment_ref, allocation_id)`

<a id="tbl-decision_offsets"></a>

#### `decision_offsets`　改判沖減

降額改判取消的未付本金

僅新增，保留原紀錄。PK `(allocation_id, adjustment_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `allocation_id` PK FK | `uuid` | 是 | 權利人分配鍵 | 定位被調減的舊款項 |
| `adjustment_ref` PK FK | `text` | 是 | 沖減明細鍵 | 連同分配鍵識別負向加減款 |
| `decision_id` FK | `uuid` | 是 | 理賠決定鍵 | 區分尚未支付的減額與已付追收 |

- `(decision_id)` → `claim_decisions(decision_id)`
- `(allocation_id, adjustment_ref)` → `settlement_adjustments(allocation_id, adjustment_ref)`

<a id="tbl-collection_authorities"></a>

#### `collection_authorities`　代領授權

一筆預占的代領授權

僅新增，保留原紀錄。PK `(instruction_id, allocation_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `instruction_id` PK FK | `uuid` | 是 | 指令鍵 | 指定本次收款人 |
| `allocation_id` PK FK | `uuid` | 是 | 權利人分配鍵 | 逐位核對授權 |
| `evidence_id` PK FK | `uuid` | 是 | 授權憑據 | 追溯代理資格與期限 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(instruction_id, allocation_id)` → `instruction_lines(instruction_id, allocation_id)`

<a id="tbl-recovery_releases"></a>

#### `recovery_releases`　追收沖銷

改判撤銷尚未收回的一筆來源本金

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `decision_id` | uuid | 是 | 理賠決定鍵 |
| `recovery_id` | uuid | 是 | 原追收 |
| `payment_ref` | text | 是 | 原付款 |
| `allocation_id` | uuid | 是 | 權利人分配鍵 |
| `amount` | numeric(22,4) | 是 | 本次減免債權金額 |

<a id="tbl-recovery_receipts"></a>

#### `recovery_receipts`　理賠回收款實收

理賠回收款實收，一次入帳的金額

僅新增，保留原紀錄。PK `(receipt_key)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `receipt_key` PK | `text` | 是 | 入帳明細鍵 | 避免重複登錄同筆回收 |
| `recovery_id` FK | `uuid` | 是 | 理賠回收鍵 | 核對回收對象與權利 |
| `received_on` | `date` | 是 | 收回日 | 重建應收餘額 |
| `amount` | `numeric(22,4)` | 是 | 理賠幣實收額 | 按實際入帳分次沖銷 |

- `(recovery_id)` → `claim_recoveries(recovery_id)`

<a id="tbl-recovery_applications"></a>

#### `recovery_applications`　回收款分攤

回收款分攤，一筆實收款沖抵的一筆原付款來源

|欄位|型別|必填|用途與必要性|
|---|---|---|---|
| `receipt_key` | text | 是 | 定位實收款及其追收債權 |
| `payment_ref` | text | 是 | 指定原付款，與分配鍵共同定位 |
| `allocation_id` | uuid | 是 | 權利人分配鍵 |
| `amount` | numeric(22,4) | 是 | 本筆理賠幣金額，用於逐筆平衡 |

<a id="dict-28"></a>

### 28　會計與結案後複查

<a id="tbl-journal_entries"></a>

#### `journal_entries`　會計分錄

一筆理賠會計傳票

僅新增，保留原紀錄。PK `(journal_id)`　UK `(source_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `journal_id` PK | `uuid` | 是 | 傳票鍵 | 彙集同一過帳的借貸行 |
| `source_ref` UK | `text` | 是 | 來源過帳識別 | 依來源對帳，防止整筆重送 |
| `posted_on` | `date` | 是 | 過帳日 | 劃分會計期間 |

<a id="tbl-journal_lines"></a>

#### `journal_lines`　分錄明細

傳票的一筆借貸分錄

僅新增，保留原紀錄。PK `(journal_id, line_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `journal_id` PK FK | `uuid` | 是 | 傳票鍵 | 定位會計交易 |
| `line_no` PK | `integer` | 是 | 行次 | 同科目可多筆 |
| `account_code` | `text` | 是 | 會計科目 | 依科目對帳 |
| `currency_code` | `text` | 是 | 幣別 | 禁止跨幣直接相抵 |
| `signed_amount` | `numeric(22,4)` | 是 | 借正貸負金額 | 同傳票同幣別必須平衡 |

- `(journal_id)` → `journal_entries(journal_id)`

<a id="tbl-review_cases"></a>

#### `review_cases`　審查事項

一項審理單元的一次調查、補件、申覆或爭議

僅新增，保留原紀錄。PK `(review_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_id` PK | `uuid` | 是 | 作業鍵 | 同一審理單元可平行辦理不同事項 |
| `review_unit_id` FK | `uuid` | 是 | 審理單元鍵 | 連回案件及所涉保障 |
| `review_kind` | `text` | 是 | 作業種類 | 分辨調查、補件、訴訟或申覆 |
| `opened_at` | `timestamptz` | 是 | 開始時間 | 計算辦理期間 |

- `(review_unit_id)` → `claim_review_units(review_unit_id)`

<a id="tbl-review_evidence"></a>

#### `review_evidence`　審查憑據

作業終結採用的一份證據

僅新增，保留原紀錄。PK `(review_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_id` PK FK | `uuid` | 是 | 作業鍵 | 一項申覆或調查可有多份來源 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 保留各份原件版本 |

- `(review_id)` → `review_cases(review_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-review_decisions"></a>

#### `review_decisions`　審查所涉原決定

一次審查針對的原理賠決定

僅新增，保留原紀錄。PK `(review_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_id` PK FK | `uuid` | 是 | 審查鍵 | 申覆必須識別標的 |
| `decision_id` FK | `uuid` | 是 | 理賠決定鍵 | 多次改判後仍能回查 |

- `(review_id)` → `review_cases(review_id)`
- `(decision_id)` → `claim_decisions(decision_id)`

<a id="tbl-review_outcomes"></a>

#### `review_outcomes`　審查結論

一次作業的終結結果

僅新增，保留原紀錄。PK `(review_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `review_id` PK FK | `uuid` | 是 | 作業鍵 | 每次只保留一份終結記錄 |
| `closed_at` | `timestamptz` | 是 | 終結時間 | 判定是否仍待處理 |
| `result_code` | `text` | 是 | 結果 | 決定後續核定或重啟 |
| `replacement_id` FK | `uuid` | 否 | 履行申覆的新核定 | 改判時指向取代原判的實際版本 |

- `(review_id)` → `review_cases(review_id)`
- `(replacement_id)` → `claim_decisions(decision_id)`

<a id="normal"></a>
<a id="fd"></a>

## 4. 正規化與相依

¹ 版本鍵為識別用途，義務的業務候選鍵為審理單元加義務參照。收回分攤由收款鍵與實付行共同決定金額，追收鍵由收款鍵取得，避免重複保存。付款指令行決定利息分量，實付依原指令取得分拆。齊備日只依齊備版本，期限由齊備版本、目的與判斷時點決定。在本節粒度與規則下通過。每列屬性為候選鍵聯集加右欄非主屬性。每個最小鍵決定該列所有非主屬性。複合鍵的各部分只識別來源、版本或分段，不能單獨決定該次結果。全主屬性關聯依組合排重。授權鍵可空，僅有值時唯一。外部規則版本及判準版本均不可變，版本定義由來源系統管理，尚未驗證外部函數相依。

發生鍵僅在案件、保障、給付項次與受保對象組合內唯一，與審理單元鍵構成兩組候選鍵。發生清單的原件不複寫到審理單元。共用池由契約項次決定，理算採用行不存池碼。制度決定單位、幣別及核對方式，帳戶只保存共享範圍、期間及上限。目標占用是本次理算事實，異動是獨立過帳，兩者須逐帳戶核對。

保障與項次共同決定給付種類及約定版本，受理分類獨立於給付種類。審理單元以保障、項次和對象複合外鍵引用適用清單，不複製商品名稱、條款版本或給付種類。覆核序號只在理算內唯一，事故原因與憑據為兩個獨立集合。個人權利金額是核定事實，分配是履行增額，差額為衍生值。下表按已知相依列出條件，未證明所有外部業務相依。

準備金用途決定成本性質，異動只存明細鍵。收據行與就醫是多對多，橋接表不存費用。前版核定鍵僅於非空時唯一，屬條件唯一索引。現金權利總額是核定事實，差額、在途與可支付額由檢視表推得。帳戶、保障與核定之間的適用關係分表保存。

各表每組候選鍵皆決定整列，第一組為 PK，主屬性取全部候選鍵的聯集。每格一值，重複項目逐列記載。結論只在已列規則且無額外非鍵相依時成立。核定透過理算鍵取得審理單元，期款透過給付鍵取得核定，無須複寫上層鍵。輸入按理算、項目與項次完整決定。核定可由理算鍵或核定鍵識別，避免一個試算結果產生兩筆正式核定。單位鍵決定所屬組織及單位代碼，任職只引用單位鍵。單位名稱與上級可分別異動，因此各自依單位、生效日與登錄時間分開保存。團險理算由任職版本取得單位，由加保版本取得被保險人，不複製名稱與方案。舊資料無法保證無損還原。

BR-29 的審理單元、判準與部位只存於認定標的。每次結論取決於認定鍵，前後關係取決於兩個認定鍵，採用角色取決於理算與認定。BR-30 的協調方式只依目標給付及規則版本決定。來源核定金額由決定取得。扣抵行號有值時才構成理算內的替代識別。

<a id="nf-1"></a>

### 1　主體與組織

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`parties`](#tbl-parties)　主體 | (party_id) | party_kind, display_name, lock_version | BR-01 條件成立時符合 |
| [`persons`](#tbl-persons)　自然人 | (party_id) | birth_date, gender_code, lock_version | BR-01 條件成立時符合 |
| [`party_identifiers`](#tbl-party_identifiers)　主體識別資料 | (party_id, identifier_scheme, identifier_value) | 全為主屬性 | BR-01 條件成立時符合 |
| [`organizations`](#tbl-organizations)　組織 | (party_id) | 全為主屬性 | BR-15 條件成立時符合 |
| [`organization_units`](#tbl-organization_units)　組織單位 | (unit_id)、(organization_id, unit_code) | 全為主屬性 | BR-15 條件成立時符合 |
| [`unit_names`](#tbl-unit_names)　單位名稱 | (unit_id, valid_from, recorded_at) | unit_name | BR-15 條件成立時符合 |
| [`organization_unit_relations`](#tbl-organization_unit_relations)　單位關聯 | (child_unit_id, valid_from, recorded_at) | parent_unit_id | BR-15 條件成立時符合 |
| [`party_roles`](#tbl-party_roles)　組織角色 | (party_id, organization_id, role_code, valid_from, recorded_at) | valid_until | BR-15 條件成立時符合 |
| [`party_assignments`](#tbl-party_assignments)　任職及成員歸屬 | (assignment_id)、(party_id, unit_id, assignment_code, valid_from, recorded_at) | valid_until | BR-15 條件成立時符合 |

<a id="nf-2"></a>

### 2　憑據與身分查證

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`evidence_sources`](#tbl-evidence_sources)　憑據來源 | (source_code) | source_name, lock_version | BR-10 條件成立時符合 |
| [`evidence_types`](#tbl-evidence_types)　憑據類別 | (type_code) | type_name, lock_version | BR-10 條件成立時符合 |
| [`evidence_records`](#tbl-evidence_records)　來源憑據 | (evidence_id)、(source_code, source_ref, version_ref) | type_code, issuer_party_id, received_at | BR-10 條件成立時符合 |
| [`identity_evidence`](#tbl-identity_evidence)　待查證身分記載 | (identity_entry_id)、(evidence_id, entry_no) | party_kind, identifier_scheme, identifier_value, birth_date, gender_code | BR-01 條件成立時符合 |
| [`identity_reviews`](#tbl-identity_reviews)　身分查證結果 | (identity_entry_id, reviewed_at) | party_id, reviewer_ref, reason | BR-01 條件成立時符合 |
| [`identity_review_evidence`](#tbl-identity_review_evidence)　身分查證憑據 | (identity_entry_id, reviewed_at, evidence_id) | 全為主屬性 | BR-10 條件成立時符合 |

<a id="nf-3"></a>

### 3　契約與承保對象

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`policy_versions`](#tbl-policy_versions)　保險契約版本 | (policy_version_ref)、(policy_ref, version_code) | 全為主屬性 | BR-05 條件成立時符合 |
| [`policy_roles`](#tbl-policy_roles)　保險契約關係人 | (policy_version_ref, party_id, role_code) | 全為主屬性 | BR-05 條件成立時符合 |
| [`risk_objects`](#tbl-risk_objects)　實體財物 | (object_id)、(object_kind, object_ref) | lock_version | BR-09 條件成立時符合 |
| [`insured_subjects`](#tbl-insured_subjects)　保險標的 | (subject_id) | subject_type | BR-09 條件成立時符合 |
| [`subject_parties`](#tbl-subject_parties)　主體標的 | (subject_id)、(party_id) | 全為主屬性 | BR-09 條件成立時符合 |
| [`subject_properties`](#tbl-subject_properties)　財物標的 | (subject_id)、(object_id) | 全為主屬性 | BR-09 條件成立時符合 |
| [`subject_liabilities`](#tbl-subject_liabilities)　法律責任標的 | (subject_id)、(party_id, scope_ref) | 全為主屬性 | BR-09 條件成立時符合 |
| [`subject_interests`](#tbl-subject_interests)　經濟利益標的 | (subject_id)、(party_id, interest_ref) | 全為主屬性 | BR-09 條件成立時符合 |
| [`subject_groups`](#tbl-subject_groups)　群體標的 | (subject_id)、(rule_ref) | 全為主屬性 | BR-09 條件成立時符合 |

<a id="nf-4"></a>

### 4　險種、附約與給付項目

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`policy_coverages`](#tbl-policy_coverages)　承保項目 | (coverage_id)、(policy_version_ref, coverage_ref) | coverage_scope, component_kind, product_version_ref | BR-09 條件成立時符合 |
| [`coverage_subjects`](#tbl-coverage_subjects)　承保對象 | (coverage_id, subject_id) | 全為主屬性 | BR-09 條件成立時符合 |
| [`coverage_relations`](#tbl-coverage_relations)　承保項目關聯 | (coverage_id, related_coverage_id, relation_code) | 全為主屬性 | BR-17 條件成立時符合 |
| [`coverage_effectivity`](#tbl-coverage_effectivity)　承保效力異動 | (coverage_id, effective_on, recorded_at) | status_code | BR-17 條件成立時符合 |
| [`benefit_types`](#tbl-benefit_types)　給付種類 | (benefit_code) | benefit_name | BR-17 條件成立時符合 |
| [`coverage_benefits`](#tbl-coverage_benefits)　保險給付項目 | (coverage_id, benefit_ref) | benefit_code, terms_ref, expense_pool | BR-17 條件成立時符合 |
| [`benefit_term_applications`](#tbl-benefit_term_applications)　給付條款適用 | (coverage_id, benefit_ref, modifier_id) | 全為主屬性 | BR-17 條件成立時符合 |
| [`benefit_subjects`](#tbl-benefit_subjects)　給付適用對象 | (coverage_id, benefit_ref, subject_id) | 全為主屬性 | BR-17 條件成立時符合 |

<a id="nf-5"></a>

### 5　團險與方案

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`group_coverage_units`](#tbl-group_coverage_units)　團險承保單位 | (coverage_id, unit_id) | plan_ref | BR-16 條件成立時符合 |
| [`group_enrollments`](#tbl-group_enrollments)　團險加退保 | (enrollment_id)、(coverage_id, insured_id, member_id, valid_from, recorded_at) | valid_until | BR-16 條件成立時符合 |
| [`enrollment_evidence`](#tbl-enrollment_evidence)　加退保憑據 | (enrollment_id, evidence_id) | 全為主屬性 | BR-16 條件成立時符合 |
| [`group_exclusions`](#tbl-group_exclusions)　團險資格排除 | (run_id) | reason | BR-18 條件成立時符合 |
| [`plan_benefits`](#tbl-plan_benefits)　團險方案給付 | (plan_ref, coverage_id, benefit_ref) | 全為主屬性 | BR-20 條件成立時符合 |

<a id="nf-6"></a>

### 6　給付規則與判準

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`calculation_rule_versions`](#tbl-calculation_rule_versions)　理算規則版本 | (rule_version_id)、(rule_code, version_code) | valid_from, valid_until, recorded_at, artifact_ref | BR-11 條件成立時符合 |
| [`benefit_rules`](#tbl-benefit_rules)　保險給付規則 | (coverage_id, benefit_ref, rule_version_id) | 全為主屬性 | BR-17 條件成立時符合 |
| [`rule_modifiers`](#tbl-rule_modifiers)　規則包修改條款 | (rule_version_id, modifier_id) | 全為主屬性 | BR-20 條件成立時符合 |
| [`benefit_criteria`](#tbl-benefit_criteria)　給付要件 |(coverage_id,benefit_ref,criterion_ref)|全為主屬性|通過¹|
| [`criterion_outcomes`](#tbl-criterion_outcomes)　判準允許結果 |(criterion_ref,result_code)|全為主屬性|通過¹|
| [`benefit_coordination_rules`](#tbl-benefit_coordination_rules)　給付項目協調規則 | (coverage_id,benefit_ref,rule_version_id) | mode_code | BR-30 條件成立時符合 |
| [`benefit_dependencies`](#tbl-benefit_dependencies)　給付項目間的扣抵與互斥 | (coverage_id,benefit_ref,rule_version_id,source_coverage_id,source_benefit_ref) | 全為主屬性 | BR-30 條件成立時符合 |
| [`benefit_deadline_rules`](#tbl-benefit_deadline_rules)　給付期限規則 |(coverage_id,benefit_ref,rule_ref)|全為主屬性|通過¹|
| [`required_reviews`](#tbl-required_reviews)　必要覆核 | (rule_version_id, stage_code) | 全為主屬性 | BR-20 條件成立時符合 |
| [`expense_caps`](#tbl-expense_caps)　純實支給付項目 |(coverage_id,benefit_ref)|全為主屬性|通過¹|

<a id="nf-7"></a>

### 7　限額設定

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`limit_programs`](#tbl-limit_programs)　限額制度 | (program_ref) | scope_kind, unit_code, currency_code, mode_code | BR-22 條件成立時符合 |
| [`limit_scopes`](#tbl-limit_scopes)　限額歸屬範圍 | (scope_ref) | scope_kind, party_id, incident_id, subject_id | BR-22 條件成立時符合 |
| [`limit_accounts`](#tbl-limit_accounts)　限額帳戶 | (account_ref)、(program_ref, scope_ref, valid_from) | valid_until, ceiling | BR-22 條件成立時符合 |
| [`coverage_limits`](#tbl-coverage_limits)　給付適用限額 | (coverage_id, benefit_ref, program_ref) | 全為主屬性 | BR-22 條件成立時符合 |

<a id="nf-8"></a>

### 8　受理與分案

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`claim_submissions`](#tbl-claim_submissions)　理賠申請 | (submission_id) | received_at, lock_version | BR-02 條件成立時符合 |
| [`submission_items`](#tbl-submission_items)　理賠請求項目 | (item_id) | submission_id, request_code, lock_version | BR-02 條件成立時符合 |
| [`item_parties`](#tbl-item_parties)　請求項目關係人 | (item_id, party_id, role_code) | 全為主屬性 | BR-02 條件成立時符合 |
| [`item_evidence`](#tbl-item_evidence)　請求項目憑據 | (item_id, evidence_id) | 全為主屬性 | BR-10 條件成立時符合 |
| [`policy_claims`](#tbl-policy_claims)　理賠案件 | (claim_id) | policy_version_ref, currency_code, lock_version | BR-05 條件成立時符合 |
| [`claim_item_assignments`](#tbl-claim_item_assignments)　請求項目分案 | (claim_id, item_id) | assigned_at | BR-20 條件成立時符合 |
| [`claim_links`](#tbl-claim_links)　案件關聯 | (claim_id, related_id) | link_code | BR-20 條件成立時符合 |
| [`claim_identities`](#tbl-claim_identities)　案件採用身分查證 | (claim_id, identity_entry_id, reviewed_at) | 全為主屬性 | BR-18 條件成立時符合 |
| [`claim_targets`](#tbl-claim_targets)　案件比對對象 | (claim_id, subject_id) | 全為主屬性 | BR-18 條件成立時符合 |
| [`claim_events`](#tbl-claim_events)　案件狀態異動 | (claim_id, event_no) | state_code, occurred_at, actor_ref, reason | BR-12 條件成立時符合 |

<a id="nf-9"></a>

### 9　事故與成因

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`incidents`](#tbl-incidents)　申報事故 | (incident_id) | reported_on_date, lock_version | BR-02 條件成立時符合 |
| [`incident_parties`](#tbl-incident_parties)　事故關係人 | (incident_party_id)、(incident_id, party_id) | lock_version | BR-02 條件成立時符合 |
| [`incident_roles`](#tbl-incident_roles)　事故角色 | (incident_party_id, role_code) | 全為主屬性 | BR-02 條件成立時符合 |
| [`incident_categories`](#tbl-incident_categories)　事故類別 | (incident_id, category_code) | 全為主屬性 | BR-02 條件成立時符合 |
| [`incident_causes`](#tbl-incident_causes)　事故原因 | (incident_id, cause_code) | 全為主屬性 | BR-02 條件成立時符合 |
| [`item_incidents`](#tbl-item_incidents)　請求項目與事故 | (item_id, incident_id) | 全為主屬性 | BR-02 條件成立時符合 |
| [`incident_links`](#tbl-incident_links)　事故關聯 | (prior_id, subsequent_id) | 全為主屬性 | BR-03 條件成立時符合 |
| [`incident_revisions`](#tbl-incident_revisions)　事故版本 | (revision_id)、(incident_id, recorded_at) | effective_on | BR-11 條件成立時符合 |
| [`revision_causes`](#tbl-revision_causes)　事故版本原因 | (revision_id, cause_code) | 全為主屬性 | BR-18 條件成立時符合 |
| [`revision_evidence`](#tbl-revision_evidence)　事故版本憑據 | (revision_id, evidence_id) | 全為主屬性 | BR-18 條件成立時符合 |

<a id="nf-10"></a>

### 10　審理單元與派案

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`benefit_occurrences`](#tbl-benefit_occurrences)　給付審理事由 | (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref) | basis_id | BR-20 條件成立時符合 |
| [`claim_review_units`](#tbl-claim_review_units)　理賠審理單元 | (review_unit_id)、(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref) | lock_version | BR-05 條件成立時符合 |
| [`item_review_units`](#tbl-item_review_units)　請求與審理單元 | (item_id, review_unit_id) | 全為主屬性 | BR-05 條件成立時符合 |
| [`review_unit_claimants`](#tbl-review_unit_claimants)　理賠請求人 | (review_unit_id) | party_id | BR-11 條件成立時符合 |
| [`review_unit_incidents`](#tbl-review_unit_incidents)　審理單元與事故 | (review_unit_id, incident_id) | 全為主屬性 | BR-11 條件成立時符合 |
| [`affected_parties`](#tbl-affected_parties)　第三人傷者 |(review_unit_id,incident_party_id)|全為主屬性|通過¹|
| [`benefit_due_events`](#tbl-benefit_due_events)　到期給付基準 | (review_unit_id) | due_on, party_id, lock_version | BR-05 條件成立時符合 |
| [`claim_unit_assignments`](#tbl-claim_unit_assignments)　案件承辦單位 | (claim_id, duty_code, effective_at, recorded_at) | unit_id | BR-16 條件成立時符合 |
| [`review_unit_events`](#tbl-review_unit_events)　審理單元狀態異動 | (review_unit_id, event_no) | state_code, occurred_at, actor_ref, reason, reopen_kind | BR-12 條件成立時符合 |
| [`review_unit_scopes`](#tbl-review_unit_scopes)　審理單元限額歸屬 | (review_unit_id, program_ref) | scope_ref, evidence_id | BR-22 條件成立時符合 |

<a id="nf-11"></a>

### 11　承保效力與資格

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`coverage_assessments`](#tbl-coverage_assessments)　承保比對結果 | (claim_id, item_id, assessed_at) | result_code, reviewer_ref, reason | BR-18 條件成立時符合 |
| [`member_eligibility`](#tbl-member_eligibility)　成員承保資格 | (review_unit_id) | party_id, covered_from, covered_until, lock_version | BR-05 條件成立時符合 |
| [`member_eligibility_evidence`](#tbl-member_eligibility_evidence)　成員資格憑據 | (review_unit_id, evidence_id) | 全為主屬性 | BR-10 條件成立時符合 |

<a id="nf-12"></a>

### 12　補件與給付期限

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`document_requirements`](#tbl-document_requirements)　理賠應備文件 |(requirement_id) 或 (review_unit_id,requirement_ref)|requested_at|通過¹|
| [`requirement_assessments`](#tbl-requirement_assessments)　文件需求審查 |(finding_id) 或 (requirement_id,assessed_at)|result_code, reviewer_ref|通過¹|
| [`requirement_evidence`](#tbl-requirement_evidence)　文件審查憑據 |(finding_id,evidence_id)|全為主屬性|通過¹|
| [`completeness_assessments`](#tbl-completeness_assessments)　文件齊備認定 |(completeness_id) 或 (review_unit_id,assessed_at)|complete_on, assessor_ref|通過¹|
| [`claim_deadlines`](#tbl-claim_deadlines)　理賠期限 |(deadline_id) 或 (completeness_id,purpose,assessed_at)|rule_ref, due_on, starts_on, assessor_ref|通過¹|
| [`deadline_evidence`](#tbl-deadline_evidence)　期限認定憑據 |(deadline_id,evidence_id)|全為主屬性|通過¹|

<a id="nf-13"></a>

### 13　準備金

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`reserve_categories`](#tbl-reserve_categories)　準備金類別 | (category_code) | cost_type | BR-05 條件成立時符合 |
| [`claim_reserve_lines`](#tbl-claim_reserve_lines)　個案賠款準備金明細 | (reserve_line_id)、(review_unit_id, category_code) | 全為主屬性 | BR-05 條件成立時符合 |
| [`reserve_movements`](#tbl-reserve_movements)　準備金異動 | (posting_ref) | reserve_line_id, posted_on, delta_amount | BR-05 條件成立時符合 |
| [`reserve_reversals`](#tbl-reserve_reversals)　準備金沖正 | (original_ref)、(reversing_ref) | 全為主屬性 | BR-13 條件成立時符合 |

<a id="nf-14"></a>

### 14　專項查證

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`death_findings`](#tbl-death_findings)　身故查證 | (incident_party_id, checked_at) | finding_code | BR-03 條件成立時符合 |
| [`death_finding_evidence`](#tbl-death_finding_evidence)　身故查證憑據 | (incident_party_id, checked_at, evidence_id) | 全為主屬性 | BR-10 條件成立時符合 |
| [`functional_findings`](#tbl-functional_findings)　失能及長照認定 | (finding_id) | incident_party_id, criterion_ref, result_code, effective_on | BR-03 條件成立時符合 |
| [`functional_finding_evidence`](#tbl-functional_finding_evidence)　失能及長照認定憑據 | (finding_id, evidence_id) | 全為主屬性 | BR-10 條件成立時符合 |
| [`survival_checks`](#tbl-survival_checks)　生存查證 | (check_id) | party_id, as_of_date, result_code | BR-03 條件成立時符合 |
| [`survival_check_evidence`](#tbl-survival_check_evidence)　生存查證憑據 | (check_id, evidence_id) | 全為主屬性 | BR-10 條件成立時符合 |

<a id="nf-15"></a>

### 15　診療及臨床事實

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`medical_encounters`](#tbl-medical_encounters)　就醫紀錄 | (encounter_id) | incident_party_id, encounter_type, facility_ref, started_on, ended_on, lock_version | BR-04 條件成立時符合 |
| [`ward_segments`](#tbl-ward_segments)　病房區段 | (encounter_id, started_at) | ended_at, ward_code, lock_version | BR-04 條件成立時符合 |
| [`item_stays`](#tbl-item_stays)　請求項目與住院 | (item_id, encounter_id) | 全為主屬性 | BR-04 條件成立時符合 |
| [`diagnoses`](#tbl-diagnoses)　診斷 | (incident_party_id, diagnosis_code, confirmed_on) | 全為主屬性 | BR-04 條件成立時符合 |
| [`diagnosis_evidence`](#tbl-diagnosis_evidence)　診斷憑據 | (incident_party_id, diagnosis_code, confirmed_on, evidence_id) | 全為主屬性 | BR-10 條件成立時符合 |
| [`diagnosis_versions`](#tbl-diagnosis_versions)　診斷版本 |(fact_version_id) 或 (fact_ref,recorded_at)|incident_party_id, diagnosis_code, confirmed_on, state_code|通過¹|
| [`diagnosis_sources`](#tbl-diagnosis_sources)　診斷版本來源 |(fact_version_id,evidence_id)|全為主屬性|通過¹|
| [`procedures`](#tbl-procedures)　手術及處置 | (procedure_id) | incident_party_id, procedure_code, performed_on, lock_version | BR-04 條件成立時符合 |
| [`assessments`](#tbl-assessments)　臨床評估 | (assessment_id) | incident_party_id, assessed_on, lock_version | BR-04 條件成立時符合 |
| [`assessment_metrics`](#tbl-assessment_metrics)　量表指標 | (instrument_code, version_code, metric_code) | 全為主屬性 | BR-04 條件成立時符合 |
| [`assessment_results`](#tbl-assessment_results)　量測結果 | (assessment_id, instrument_code, version_code, metric_code) | measured_value, lock_version | BR-04 條件成立時符合 |

<a id="nf-16"></a>

### 16　收據與費用歸屬

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`medical_receipts`](#tbl-medical_receipts)　醫療收據 | (receipt_ref) | incident_party_id, currency_code, lock_version | BR-04 條件成立時符合 |
| [`receipt_lines`](#tbl-receipt_lines)　收據明細 | (receipt_ref, line_no) | reported_care_code, expense_code, self_paid, lock_version | BR-04 條件成立時符合 |
| [`receipt_line_encounters`](#tbl-receipt_line_encounters)　收據明細與就醫 | (receipt_ref, line_no, encounter_id) | 全為主屬性 | BR-04 條件成立時符合 |
| [`item_receipt_lines`](#tbl-item_receipt_lines)　請求項目與收據明細 | (item_id, receipt_ref, line_no) | 全為主屬性 | BR-04 條件成立時符合 |
| [`expense_splits`](#tbl-expense_splits)　費用分攤 | (receipt_ref, line_no, encounter_id) | amount | BR-19 條件成立時符合 |

<a id="nf-17"></a>

### 17　損失與責任

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`losses`](#tbl-losses)　損失 | (loss_id) | incident_party_id, object_id, loss_kind, lock_version | BR-08 條件成立時符合 |
| [`item_losses`](#tbl-item_losses)　請求項目與損失 | (item_id, loss_id) | 全為主屬性 | BR-08 條件成立時符合 |
| [`review_unit_losses`](#tbl-review_unit_losses)　審理單元與損失 | (review_unit_id, loss_id) | 全為主屬性 | BR-14 條件成立時符合 |
| [`loss_assessment_evidence`](#tbl-loss_assessment_evidence)　定損憑據 | (decision_id, loss_id, evidence_id) | 全為主屬性 | BR-10 條件成立時符合 |
| [`liability_shares`](#tbl-liability_shares)　賠償責任分攤 | (decision_id, loss_id, party_id) | share_ratio | BR-08 條件成立時符合 |

<a id="nf-18"></a>

### 18　給付要件認定

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`assessment_cases`](#tbl-assessment_cases)　給付要件認定標的 | (assessment_case_id) 或 (review_unit_id,criterion_ref,assessment_ref) | 全為主屬性 | BR-29 條件成立時符合 |
| [`benefit_eligibility_assessments`](#tbl-benefit_eligibility_assessments)　保險給付要件認定 | (determination_id) | assessment_case_id, effective_on, result_code, assessed_at, assessor_ref | BR-29 條件成立時符合 |
| [`assessment_relations`](#tbl-assessment_relations)　認定前後關係 | (previous_id,replacement_id) | relation_type, reason | BR-29 條件成立時符合 |
| [`assessment_evidence`](#tbl-assessment_evidence)　給付要件認定憑據 |(determination_id,evidence_id)|全為主屬性|通過¹|
| [`assessment_diagnoses`](#tbl-assessment_diagnoses)　採信診斷 |(determination_id,fact_version_id)|全為主屬性|通過¹|
| [`assessment_procedures`](#tbl-assessment_procedures)　採信手術 |(determination_id,procedure_id)|全為主屬性|通過¹|
| [`assessment_observations`](#tbl-assessment_observations)　採信量測 |(determination_id,assessment_id,instrument_code,version_code,metric_code)|全為主屬性|通過¹|

<a id="nf-19"></a>

### 19　理算基準與採信

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`claim_calculations`](#tbl-claim_calculations)　理賠理算 | (run_id) | review_unit_id, rule_version_id, basis_on, knowledge_at, calculated_at, snapshot_id, prepared_by | BR-11 條件成立時符合 |
| [`run_basis_dates`](#tbl-run_basis_dates)　理算基準日 | (run_id, purpose, basis_on) | evidence_id | BR-20 條件成立時符合 |
| [`run_terms`](#tbl-run_terms)　修改條款判斷 | (run_id, modifier_id) | result_code, reason | BR-20 條件成立時符合 |
| [`run_group_basis`](#tbl-run_group_basis)　團險理算依據 | (run_id) | assignment_id, enrollment_id | BR-16 條件成立時符合 |
| [`run_identities`](#tbl-run_identities)　理算採用身分查證 | (run_id, identity_entry_id, reviewed_at) | 全為主屬性 | BR-20 條件成立時符合 |
| [`run_incidents`](#tbl-run_incidents)　理算採用事故 | (run_id, revision_id) | 全為主屬性 | BR-11 條件成立時符合 |
| [`run_evidence`](#tbl-run_evidence)　理算憑據 | (run_id, evidence_id) | 全為主屬性 | BR-11 條件成立時符合 |
| [`run_assessments`](#tbl-run_assessments)　理算採信認定 | (run_id,determination_id) | basis_role | BR-29 條件成立時符合 |

<a id="nf-20"></a>

### 20　理算與前項給付

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`calculation_inputs`](#tbl-calculation_inputs)　理算輸入 | (run_id, input_code, item_no) | number_value, code_value | BR-11 條件成立時符合 |
| [`input_evidence`](#tbl-input_evidence)　理算輸入憑據 | (run_id, input_code, item_no, evidence_id) | 全為主屬性 | BR-20 條件成立時符合 |
| [`calculation_items`](#tbl-calculation_items)　理算明細 | (run_id, line_no) | component_code, amount | BR-11 條件成立時符合 |
| [`calculation_prior_awards`](#tbl-calculation_prior_awards)　理算引用的其他項目核定 | (run_id,source_decision_id) | line_no | BR-30 條件成立時符合 |
| [`calculation_adjustments`](#tbl-calculation_adjustments)　理算調整 | (run_id, adjustment_no) | delta_amount, reason, actor_ref | BR-11 條件成立時符合 |
| [`run_expenses`](#tbl-run_expenses)　理算認列費用 | (run_id, receipt_ref, line_no, encounter_id) | recognized | BR-19 條件成立時符合 |
| [`benefit_eligibility_periods`](#tbl-benefit_eligibility_periods)　持續給付資格期間 | (run_id, valid_from) | valid_until, state_code | BR-11 條件成立時符合 |
| [`run_limits`](#tbl-run_limits)　理算限額用量 | (run_id, account_ref) | target_usage, basis_ref | BR-19 條件成立時符合 |
| [`limit_bases`](#tbl-limit_bases)　限額分攤依據 |(run_id,program_ref,evidence_id,source_line)|basis_on, usage_qty|通過¹|

<a id="nf-21"></a>

### 21　覆核與例外

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`review_candidates`](#tbl-review_candidates)　候選手術 |(claim_id,coverage_id,benefit_ref,procedure_id)|evidence_id|通過¹|
| [`candidate_results`](#tbl-candidate_results)　候選手術處理結果 |(claim_id,coverage_id,benefit_ref,procedure_id,reviewed_at)|review_unit_id, reason, reviewer_ref|通過¹|
| [`run_reviews`](#tbl-run_reviews)　理算覆核 | (run_id, step_no) | stage_code, actor_ref, reviewed_at, authority_ref, result_code | BR-18 條件成立時符合 |
| [`rule_conclusions`](#tbl-rule_conclusions)　規則建議結果 |(run_id)|outcome, evidence_id|通過¹|
| [`decision_exceptions`](#tbl-decision_exceptions)　例外核准 |(run_id)|approved_code, authority_ref, reason, evidence_id|通過¹|

<a id="nf-22"></a>

### 22　核賠與通知

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`claim_decisions`](#tbl-claim_decisions)　理賠決定 | (decision_id)、(run_id) | cash_entitlement, prior_decision_id, decided_at, decision_code, reason, reviewer_ref | BR-05 條件成立時符合 |
| [`decision_evidence`](#tbl-decision_evidence)　理賠決定憑據 | (decision_id, evidence_id) | weight_code, reason | BR-10 條件成立時符合 |
| [`decision_deaths`](#tbl-decision_deaths)　核賠採用身故查證 | (decision_id) | incident_party_id, checked_at | BR-06 條件成立時符合 |
| [`decision_causes`](#tbl-decision_causes)　核賠採用事故原因 | (decision_id, incident_id, cause_code) | finding_code | BR-06 條件成立時符合 |
| [`decision_findings`](#tbl-decision_findings)　核賠採用失能與長照認定 | (decision_id, finding_id) | basis_role | BR-06 條件成立時符合 |
| [`decision_survival`](#tbl-decision_survival)　核賠採用生存查證 | (decision_id) | check_id | BR-06 條件成立時符合 |
| [`decision_losses`](#tbl-decision_losses)　核定損失 | (decision_id, loss_id) | assessed_amount, liability_mode | BR-08 條件成立時符合 |
| [`decision_seals`](#tbl-decision_seals)　理賠決定封存 | (decision_id) | sealed_at | BR-18 條件成立時符合 |
| [`decision_notices`](#tbl-decision_notices)　理賠決定通知 | (decision_id, recipient_id, evidence_id) | 全為主屬性 | BR-21 條件成立時符合 |
| [`limit_movements`](#tbl-limit_movements)　限額異動 | (decision_id, account_ref) | delta_amount | BR-11 條件成立時符合 |

<a id="nf-23"></a>

### 23　給付權利與義務

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`beneficiary_findings`](#tbl-beneficiary_findings)　給付權利人認定 | (decision_id, beneficiary_id) | basis_code, result_code, right_amount | BR-07 條件成立時符合 |
| [`beneficiary_finding_evidence`](#tbl-beneficiary_finding_evidence)　給付權利認定憑據 | (decision_id, beneficiary_id, evidence_id) | 全為主屬性 | BR-10 條件成立時符合 |
| [`benefit_obligations`](#tbl-benefit_obligations)　保險給付義務 |(obligation_id) 或 (review_unit_id,obligation_ref)|全為主屬性|通過¹|
| [`period_rights`](#tbl-period_rights)　各版給付權利 |(decision_id,beneficiary_id,obligation_id)|amount|通過¹|
| [`awarded_benefits`](#tbl-awarded_benefits)　核定給付內容 | (benefit_id)、(decision_id, benefit_kind) | 全為主屬性 | BR-12 條件成立時符合 |
| [`premium_waivers`](#tbl-premium_waivers)　保費豁免 | (benefit_id, premium_ref, starts_on) | ends_before | BR-06 條件成立時符合 |
| [`waiver_events`](#tbl-waiver_events)　豁免狀態異動 | (benefit_id, premium_ref, starts_on, effective_on) | state_code, evidence_id | BR-21 條件成立時符合 |
| [`fund_redemptions`](#tbl-fund_redemptions)　基金贖回 | (trade_ref) | decision_id, fund_ref, valuation_on, units, proceeds | BR-06 條件成立時符合 |

<a id="nf-24"></a>

### 24　分期與分配

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`benefit_installments`](#tbl-benefit_installments)　保險給付期次 | (installment_id)、(benefit_id, installment_no) | due_on, approved_amount, entitlement_on, obligation_id | BR-07 條件成立時符合 |
| [`installment_survival`](#tbl-installment_survival)　期次生存查證 | (installment_id, check_id) | 全為主屬性 | BR-07 條件成立時符合 |
| [`installment_findings`](#tbl-installment_findings)　期次失能與長照認定 | (installment_id, finding_id) | 全為主屬性 | BR-07 條件成立時符合 |
| [`installment_events`](#tbl-installment_events)　期次付款管制 | (installment_id, event_no) | state_code, evidence_id | BR-21 條件成立時符合 |
| [`benefit_allocations`](#tbl-benefit_allocations)　給付權利人分配明細 | (allocation_id)、(installment_id, beneficiary_id) | principal | BR-07 條件成立時符合 |
| [`settlement_adjustments`](#tbl-settlement_adjustments)　給付結算調整 | (allocation_id, adjustment_ref) | adjustment_code, amount | BR-07 條件成立時符合 |

<a id="nf-25"></a>

### 25　遲延利息

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`late_interest_calculations`](#tbl-late_interest_calculations)　遲延利息理算 |(calculation_id) 或 (allocation_id,calculated_at)|deadline_id, until_on, evidence_id|通過¹|
| [`interest_suspensions`](#tbl-interest_suspensions)　停計期間 |(calculation_id,from_on)|until_on, reason_code, evidence_id|通過¹|
| [`interest_segments`](#tbl-interest_segments)　計息區段 |(calculation_id,from_on)|until_on, principal, annual_rate, amount|通過¹|
| [`late_interest_decisions`](#tbl-late_interest_decisions)　遲延利息核定 |(calculation_id)|decided_at, reviewer_ref, amount, reason, authorization_ref|通過¹|

<a id="nf-26"></a>

### 26　付款與退匯

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`settlement_authorizations`](#tbl-settlement_authorizations)　結算調整授權 | (authorization_ref) | allocation_id, adjustment_code, amount, approver_ref, evidence_id, accrual_from, accrual_until | BR-21 條件成立時符合 |
| [`fx_confirmations`](#tbl-fx_confirmations)　匯率確認 | (instruction_id) | rate, rounding_scale, evidence_id | BR-21 條件成立時符合 |
| [`payment_instructions`](#tbl-payment_instructions)　付款指示 | (instruction_id)、(idempotency_key) | payee_id, currency_code, requested_amount | BR-13 條件成立時符合 |
| [`instruction_lines`](#tbl-instruction_lines)　付款指示明細 | (instruction_id, allocation_id) | reserved_amount, interest_amount | BR-13 條件成立時符合 |
| [`payment_events`](#tbl-payment_events)　付款狀態異動 | (instruction_id, event_no) | state_code, occurred_at, actor_ref, reason | BR-12 條件成立時符合 |
| [`payouts`](#tbl-payouts)　實際付款 | (payment_ref)、(instruction_id) | payee_id, paid_on, currency_code, paid_amount | BR-07 條件成立時符合 |
| [`payout_lines`](#tbl-payout_lines)　實付明細 | (payment_ref, allocation_id) | settled_amount | BR-07 條件成立時符合 |
| [`payout_reversals`](#tbl-payout_reversals)　付款沖正 | (payment_ref)、(reversal_ref) | reversed_on, reason | BR-13 條件成立時符合 |
| [`interest_returns`](#tbl-interest_returns)　溢付利息收回 |(receipt_ref)|allocation_id, received_on, amount|通過¹|

<a id="nf-27"></a>

### 27　追收與抵銷

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`claim_recoveries`](#tbl-claim_recoveries)　理賠回收 | (recovery_id) | review_unit_id, recovery_kind, counterparty_id, basis_ref, expected_amount | BR-13 條件成立時符合 |
| [`decision_recoveries`](#tbl-decision_recoveries)　改判追收 | (recovery_id) | decision_id | BR-13 條件成立時符合 |
| [`recovery_sources`](#tbl-recovery_sources)　追收來源 | (recovery_id, payment_ref, allocation_id) | amount | BR-19 條件成立時符合 |
| [`decision_offsets`](#tbl-decision_offsets)　改判沖減 | (allocation_id, adjustment_ref) | decision_id | BR-13 條件成立時符合 |
| [`collection_authorities`](#tbl-collection_authorities)　代領授權 | (instruction_id, allocation_id, evidence_id) | 全為主屬性 | BR-19 條件成立時符合 |
| [`recovery_releases`](#tbl-recovery_releases)　追收沖銷 |(decision_id,recovery_id,payment_ref,allocation_id)|amount|通過¹|
| [`recovery_receipts`](#tbl-recovery_receipts)　理賠回收款實收 | (receipt_key) | recovery_id, received_on, amount | BR-13 條件成立時符合 |
| [`recovery_applications`](#tbl-recovery_applications)　回收款分攤 |(receipt_key,payment_ref,allocation_id)|amount|通過¹|

<a id="nf-28"></a>

### 28　會計與結案後複查

|英文表名與繁體中文名稱|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
| [`journal_entries`](#tbl-journal_entries)　會計分錄 | (journal_id)、(source_ref) | posted_on | BR-14 條件成立時符合 |
| [`journal_lines`](#tbl-journal_lines)　分錄明細 | (journal_id, line_no) | account_code, currency_code, signed_amount | BR-14 條件成立時符合 |
| [`review_cases`](#tbl-review_cases)　審查事項 | (review_id) | review_unit_id, review_kind, opened_at | BR-14 條件成立時符合 |
| [`review_evidence`](#tbl-review_evidence)　審查憑據 | (review_id, evidence_id) | 全為主屬性 | BR-21 條件成立時符合 |
| [`review_decisions`](#tbl-review_decisions)　審查所涉原決定 | (review_id) | decision_id | BR-18 條件成立時符合 |
| [`review_outcomes`](#tbl-review_outcomes)　審查結論 | (review_id) | closed_at, result_code, replacement_id | BR-14 條件成立時符合 |

<a id="checks"></a>

## 5. 完整性與驗收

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
|一件申請三項給付|送件一列、項目三列。完成收件時至少一項，送審前確認申請人。事故型須有事件與申請，依約到期型可免申請但須有到期事實。確認當事人符合承保版本。不同事故需分別審理時分開建立項目，避免聯集後誤配|
|單純身故|只有身故分類也可受理，不產生任何醫療列。身故日與先前受傷日不同時分列事件。分類本身不能證明死亡已核實|
|同一事故兩次住院|住院兩列。3 月 1 日至 5 日及 10 日至 12 日按過夜數是四晚加兩晚。不可用最早和最晚日期相減。只申請第二次時只連第二列，住院及收據必須屬於該項已連結的事故|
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
join evidence_types t using (type_code)
where x.incident_party_id = $1 and x.checked_at = $2
order by e.received_at, e.evidence_id;
```

### 保險標的的完整性與靜態驗收

|案例|預期結果及執行位置|
|---|---|
|同一車輛列於車體與竊盜保障|一個 PROPERTY 標的，兩列保障對應。相同對應重複寫入由主鍵拒絕|
|用車體保障搭配只有駕駛保障才承保的 B|即使兩者各自存在，審理單元複合外鍵仍拒絕這個配對|
|案件屬甲版，所選保障屬乙版|審理單元版本觸發器拒絕。既有案件或保障不可直接改掛版本|
|PARTY 主表沒有子型、填成財物或同時存在兩種子型|延後約束觸發器在交易提交時拒絕。主表與相符子型須同交易新增，不可分開自動提交|
|未具名乘客申請|服務在核定前查核規則版本、成員身分、乘車證明及事件。無資格不得核給，不能另建假承保關係|
|尚未辨識適用保障|保留原理賠請求項目待分案，不建立虛構審理單元。完全無對應保障的收件退件流程由受理端處理|

寫入端須限制對已保險標的、保障項次及資格規則的原地改寫。標的內容改變時建立新標的及適用版本，避免改變歷史核定。受理端禁止 TRUNCATE 及停用約束。觸發器在一般列寫入時檢查，使用固定且受信任的 schema 搜尋路徑。

### 跨表限制與收據驗收

- 事故關係人容許組織。服務須限制住院、診斷、手術、評估、醫療收據、功能認定及身故僅引用自然人的事故關係人。多人事故中的死亡日若與事故日不同，另建死亡事件並連回原事故。
- 收據連結須屬同一事故關係人，核付前逐行查核就醫證據。
- 例示 R1 的第 1、2 行屬住院 A，第 3 行屬住院 B，第 4 行為門診，檢視結果 MIXED、兩次住院、零待查。單獨請領 B 時只引用第 3 行。R2 只有一行待配對住院費，結果 INPATIENT、零次已連住院、一行待查。
- 服務核對損失與申請事故一致、核損項目確屬該審理單元、責任方參與該事故。每項損失的責任比例合計不可超過一，未查明部分不可自動分攤。財損使用 PROPERTY。定損額與最終給付額各自保存，防止將同一損失跨保障重複給付。
- 本版涵蓋產險共用理賠流程。查勘原件、車籍、殘值拍賣流程及再保合約計算由來源保存，本庫記錄個別回收權與實收。

### 不依賴醫療表的驗收案例

以下是靜態推演。服務須按給付代碼驗證相應明細，資料庫外鍵僅驗證已填入的關係。

|案例|預期寫入與拒絕條件|
|---|---|
|意外身故，兩名受益人|先傷後亡登錄兩事件，禁止反向成環或連結不同人。同一身故可申請一般、意外兩項，分別核定。核給時查證限 CERTIFIED 或 DECLARED，須與申請同人同事件且未撤銷。若一期核給 100 萬，兩名有權者分 60 萬及 40 萬，失格或放棄者不可分得本金。代領人只記在實際支付|
|失能加重補差額|原判及本次各建一筆認定，本次裁定連 PRIOR、CURRENT，核對同人、時間及適用標準。若依條款本次權利總額 50 萬，已核付 30 萬，本版權利記 50 萬，本次新增期款 20 萬。不得把舊判與新權利總額直接相加|
|滿期、生存及年金|可由保單版本、案件、審理單元、到期基準直接起案。應查生存時，證明須指向條款指定者及適用日期，結果為 ALIVE。一次金只建一期。年金逐期核對保證期及生存條件，查核缺漏時阻止該期撥款，先前已付期不受影響|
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
|同一收據拆成不同池、跨人、跨事故或未經申請|理算行無自由輸入池鍵，改由契約給付決定。無對應申請、就醫者或事故均拒絕|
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

<a id="ddl"></a>

## 6. 完整 PostgreSQL 16 建置 DDL

兩版擇一，使用獨立空白 schema、受信任的搜尋路徑與 PL/pgSQL。交易一律採 SERIALIZABLE。已做文字及結構靜態檢查，未執行 SQL 或渲染 Mermaid。

```sql
-- 1 主體與組織 · parties　主體
create table parties (
    party_id uuid not null,
    party_kind text not null,
    display_name text not null,
    lock_version bigint not null default 1,
    primary key (party_id),
    check (btrim(party_kind) <> ''),
    check (btrim(display_name) <> ''),
    check (party_kind in ('PERSON','ORG')),
    check (lock_version >= 1)
);

-- 1 主體與組織 · persons　自然人
create table persons (
    party_id uuid not null,
    birth_date date,
    gender_code text,
    lock_version bigint not null default 1,
    primary key (party_id),
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (btrim(gender_code) <> ''),
    check (lock_version >= 1)
);

-- 1 主體與組織 · party_identifiers　主體識別資料
create table party_identifiers (
    party_id uuid not null,
    identifier_scheme text not null,
    identifier_value text not null,
    primary key (party_id, identifier_scheme, identifier_value),
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (btrim(identifier_scheme) <> ''),
    check (btrim(identifier_value) <> '')
);

-- 1 主體與組織 · organizations　組織
create table organizations (
    party_id uuid not null,
    primary key (party_id),
    foreign key (party_id) references parties (party_id) on delete restrict
);

-- 1 主體與組織 · organization_units　組織單位
create table organization_units (
    unit_id uuid not null,
    organization_id uuid not null,
    unit_code text not null,
    primary key (unit_id),
    unique (organization_id, unit_code),
    foreign key (organization_id) references organizations (party_id) on delete restrict,
    check (btrim(unit_code) <> '')
);

-- 1 主體與組織 · unit_names　單位名稱
create table unit_names (
    unit_id uuid not null,
    valid_from date not null,
    recorded_at timestamptz not null,
    unit_name text not null,
    primary key (unit_id, valid_from, recorded_at),
    foreign key (unit_id) references organization_units (unit_id) on delete restrict,
    check (btrim(unit_name) <> '')
);

-- 1 主體與組織 · organization_unit_relations　單位關聯
create table organization_unit_relations (
    child_unit_id uuid not null,
    valid_from date not null,
    recorded_at timestamptz not null,
    parent_unit_id uuid,
    primary key (child_unit_id, valid_from, recorded_at),
    foreign key (child_unit_id) references organization_units (unit_id) on delete restrict,
    foreign key (parent_unit_id) references organization_units (unit_id) on delete restrict,
    check (parent_unit_id <> child_unit_id)
);

-- 1 主體與組織 · party_roles　組織角色
create table party_roles (
    party_id uuid not null,
    organization_id uuid not null,
    role_code text not null,
    valid_from date not null,
    recorded_at timestamptz not null,
    valid_until date,
    primary key (party_id, organization_id, role_code, valid_from, recorded_at),
    foreign key (party_id) references parties (party_id) on delete restrict,
    foreign key (organization_id) references organizations (party_id) on delete restrict,
    check (btrim(role_code) <> ''),
    check (valid_until is null or valid_until >= valid_from)
);

-- 1 主體與組織 · party_assignments　任職及成員歸屬
create table party_assignments (
    assignment_id uuid not null,
    party_id uuid not null,
    unit_id uuid not null,
    assignment_code text not null,
    valid_from date not null,
    recorded_at timestamptz not null,
    valid_until date,
    primary key (assignment_id),
    unique (party_id, unit_id, assignment_code, valid_from, recorded_at),
    foreign key (party_id) references persons (party_id) on delete restrict,
    foreign key (unit_id) references organization_units (unit_id) on delete restrict,
    check (btrim(assignment_code) <> ''),
    check (valid_until is null or valid_until >= valid_from)
);

-- 2 憑據與身分查證 · evidence_sources　憑據來源
create table evidence_sources (
    source_code text not null,
    source_name text not null,
    lock_version bigint not null default 1,
    primary key (source_code),
    check (btrim(source_code) <> ''),
    check (btrim(source_name) <> ''),
    check (lock_version >= 1)
);

-- 2 憑據與身分查證 · evidence_types　憑據類別
create table evidence_types (
    type_code text not null,
    type_name text not null,
    lock_version bigint not null default 1,
    primary key (type_code),
    check (btrim(type_code) <> ''),
    check (btrim(type_name) <> ''),
    check (lock_version >= 1)
);

-- 2 憑據與身分查證 · evidence_records　來源憑據
create table evidence_records (
    evidence_id uuid not null,
    source_code text not null,
    source_ref text not null,
    version_ref text not null,
    type_code text not null,
    issuer_party_id uuid,
    received_at timestamptz not null,
    primary key (evidence_id),
    unique (source_code, source_ref, version_ref),
    foreign key (source_code) references evidence_sources (source_code) on delete restrict,
    foreign key (type_code) references evidence_types (type_code) on delete restrict,
    foreign key (issuer_party_id) references parties (party_id) on delete restrict,
    check (btrim(source_code) <> ''),
    check (btrim(source_ref) <> ''),
    check (btrim(version_ref) <> ''),
    check (btrim(type_code) <> '')
);

-- 2 憑據與身分查證 · identity_evidence　待查證身分記載
create table identity_evidence (
    identity_entry_id uuid not null,
    evidence_id uuid not null,
    entry_no integer not null,
    party_kind text not null,
    identifier_scheme text not null,
    identifier_value text not null,
    birth_date date,
    gender_code text,
    primary key (identity_entry_id),
    unique (evidence_id, entry_no),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    check (entry_no > 0),
    check (btrim(party_kind) <> ''),
    check (btrim(identifier_scheme) <> ''),
    check (btrim(identifier_value) <> ''),
    check (btrim(gender_code) <> ''),
    check (party_kind in ('PERSON','ORG')),
    check (party_kind = 'PERSON' or (birth_date is null and gender_code is null))
);

-- 2 憑據與身分查證 · identity_reviews　身分查證結果
create table identity_reviews (
    identity_entry_id uuid not null,
    reviewed_at timestamptz not null,
    party_id uuid,
    reviewer_ref text not null,
    reason text not null,
    primary key (identity_entry_id, reviewed_at),
    foreign key (identity_entry_id) references identity_evidence (identity_entry_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (btrim(reviewer_ref) <> ''),
    check (btrim(reason) <> '')
);

-- 2 憑據與身分查證 · identity_review_evidence　身分查證憑據
create table identity_review_evidence (
    identity_entry_id uuid not null,
    reviewed_at timestamptz not null,
    evidence_id uuid not null,
    primary key (identity_entry_id, reviewed_at, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (identity_entry_id, reviewed_at) references identity_reviews (identity_entry_id, reviewed_at) on delete restrict
);

-- 3 契約與承保對象 · policy_versions　保險契約版本
create table policy_versions (
    policy_version_ref text not null,
    policy_ref text not null,
    version_code text not null,
    primary key (policy_version_ref),
    unique (policy_ref, version_code),
    check (btrim(policy_version_ref) <> ''),
    check (btrim(policy_ref) <> ''),
    check (btrim(version_code) <> '')
);

-- 3 契約與承保對象 · policy_roles　保險契約關係人
create table policy_roles (
    policy_version_ref text not null,
    party_id uuid not null,
    role_code text not null,
    primary key (policy_version_ref, party_id, role_code),
    foreign key (policy_version_ref) references policy_versions (policy_version_ref) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (btrim(policy_version_ref) <> ''),
    check (btrim(role_code) <> '')
);

-- 3 契約與承保對象 · risk_objects　實體財物
create table risk_objects (
    object_id uuid not null,
    object_kind text not null,
    object_ref text not null,
    lock_version bigint not null default 1,
    primary key (object_id),
    unique (object_kind, object_ref),
    check (btrim(object_kind) <> ''),
    check (btrim(object_ref) <> ''),
    check (lock_version >= 1)
);

-- 3 契約與承保對象 · insured_subjects　保險標的
create table insured_subjects (
    subject_id uuid not null,
    subject_type text not null,
    primary key (subject_id),
    check (btrim(subject_type) <> ''),
    check (subject_type in ('PARTY','PROPERTY','LIABILITY','INTEREST','GROUP'))
);

-- 3 契約與承保對象 · subject_parties　主體標的
create table subject_parties (
    subject_id uuid not null,
    party_id uuid not null,
    primary key (subject_id),
    unique (party_id),
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict
);

-- 3 契約與承保對象 · subject_properties　財物標的
create table subject_properties (
    subject_id uuid not null,
    object_id uuid not null,
    primary key (subject_id),
    unique (object_id),
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
    foreign key (object_id) references risk_objects (object_id) on delete restrict
);

-- 3 契約與承保對象 · subject_liabilities　法律責任標的
create table subject_liabilities (
    subject_id uuid not null,
    party_id uuid not null,
    scope_ref text not null,
    primary key (subject_id),
    unique (party_id, scope_ref),
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (btrim(scope_ref) <> '')
);

-- 3 契約與承保對象 · subject_interests　經濟利益標的
create table subject_interests (
    subject_id uuid not null,
    party_id uuid not null,
    interest_ref text not null,
    primary key (subject_id),
    unique (party_id, interest_ref),
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (btrim(interest_ref) <> '')
);

-- 3 契約與承保對象 · subject_groups　群體標的
create table subject_groups (
    subject_id uuid not null,
    rule_ref text not null,
    primary key (subject_id),
    unique (rule_ref),
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
    check (btrim(rule_ref) <> '')
);

-- 4 險種、附約與給付項目 · policy_coverages　承保項目
create table policy_coverages (
    coverage_id uuid not null,
    policy_version_ref text not null,
    coverage_scope text not null,
    coverage_ref text not null,
    component_kind text not null,
    product_version_ref text not null,
    primary key (coverage_id),
    unique (policy_version_ref, coverage_ref),
    foreign key (policy_version_ref) references policy_versions (policy_version_ref) on delete restrict,
    check (btrim(policy_version_ref) <> ''),
    check (btrim(coverage_scope) <> ''),
    check (coverage_scope in ('GROUP','NON_GROUP')),
    check (btrim(coverage_ref) <> ''),
    check (btrim(component_kind) <> ''),
    check (btrim(product_version_ref) <> ''),
    check (component_kind in ('BASE','RIDER','ENDORSEMENT'))
);

-- 4 險種、附約與給付項目 · coverage_subjects　承保對象
create table coverage_subjects (
    coverage_id uuid not null,
    subject_id uuid not null,
    primary key (coverage_id, subject_id),
    foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict
);

-- 4 險種、附約與給付項目 · coverage_relations　承保項目關聯
create table coverage_relations (
    coverage_id uuid not null,
    related_coverage_id uuid not null,
    relation_code text not null,
    primary key (coverage_id, related_coverage_id, relation_code),
    foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
    foreign key (related_coverage_id) references policy_coverages (coverage_id) on delete restrict,
    check (btrim(relation_code) <> ''),
    check (coverage_id <> related_coverage_id),
    check (relation_code in ('ATTACHED','MODIFIES'))
);

-- 4 險種、附約與給付項目 · coverage_effectivity　承保效力異動
create table coverage_effectivity (
    coverage_id uuid not null,
    effective_on date not null,
    recorded_at timestamptz not null,
    status_code text not null,
    primary key (coverage_id, effective_on, recorded_at),
    foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
    check (btrim(status_code) <> ''),
    check (status_code in ('ACTIVE','SUSPENDED','ENDED'))
);

-- 4 險種、附約與給付項目 · benefit_types　給付種類
create table benefit_types (
    benefit_code text not null,
    benefit_name text not null,
    primary key (benefit_code),
    check (btrim(benefit_code) <> ''),
    check (btrim(benefit_name) <> '')
);

-- 4 險種、附約與給付項目 · coverage_benefits　保險給付項目
create table coverage_benefits (
    coverage_id uuid not null,
    benefit_ref text not null,
    benefit_code text not null,
    terms_ref text not null,
    expense_pool text,
    primary key (coverage_id, benefit_ref),
    foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
    foreign key (benefit_code) references benefit_types (benefit_code) on delete restrict,
    check (btrim(benefit_ref) <> ''),
    check (btrim(benefit_code) <> ''),
    check (btrim(terms_ref) <> ''),
    check (btrim(expense_pool) <> '')
);

-- 4 險種、附約與給付項目 · benefit_term_applications　給付條款適用
create table benefit_term_applications (
    coverage_id uuid not null,
    benefit_ref text not null,
    modifier_id uuid not null,
    primary key (coverage_id, benefit_ref, modifier_id),
    foreign key (modifier_id) references policy_coverages (coverage_id) on delete restrict,
    foreign key (coverage_id, benefit_ref) references coverage_benefits (coverage_id, benefit_ref) on delete restrict,
    check (btrim(benefit_ref) <> ''),
    check (coverage_id <> modifier_id)
);

-- 4 險種、附約與給付項目 · benefit_subjects　給付適用對象
create table benefit_subjects (
    coverage_id uuid not null,
    benefit_ref text not null,
    subject_id uuid not null,
    primary key (coverage_id, benefit_ref, subject_id),
    foreign key (coverage_id, subject_id) references coverage_subjects (coverage_id, subject_id) on delete restrict,
    foreign key (coverage_id, benefit_ref) references coverage_benefits (coverage_id, benefit_ref) on delete restrict,
    check (btrim(benefit_ref) <> '')
);

-- 5 團險與方案 · group_coverage_units　團險承保單位
create table group_coverage_units (
    coverage_id uuid not null,
    unit_id uuid not null,
    plan_ref text not null,
    primary key (coverage_id, unit_id),
    foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
    foreign key (unit_id) references organization_units (unit_id) on delete restrict,
    check (btrim(plan_ref) <> '')
);

-- 5 團險與方案 · group_enrollments　團險加退保
create table group_enrollments (
    enrollment_id uuid not null,
    coverage_id uuid not null,
    insured_id uuid not null,
    member_id uuid not null,
    valid_from date not null,
    recorded_at timestamptz not null,
    valid_until date,
    primary key (enrollment_id),
    unique (coverage_id, insured_id, member_id, valid_from, recorded_at),
    foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
    foreign key (insured_id) references persons (party_id) on delete restrict,
    foreign key (member_id) references persons (party_id) on delete restrict,
    check (valid_until is null or valid_until >= valid_from)
);

-- 5 團險與方案 · enrollment_evidence　加退保憑據
create table enrollment_evidence (
    enrollment_id uuid not null,
    evidence_id uuid not null,
    primary key (enrollment_id, evidence_id),
    foreign key (enrollment_id) references group_enrollments (enrollment_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 5 團險與方案 · plan_benefits　團險方案給付
create table plan_benefits (
    plan_ref text not null,
    coverage_id uuid not null,
    benefit_ref text not null,
    primary key (plan_ref, coverage_id, benefit_ref),
    foreign key (coverage_id, benefit_ref) references coverage_benefits (coverage_id, benefit_ref) on delete restrict,
    check (btrim(plan_ref) <> ''),
    check (btrim(benefit_ref) <> '')
);

-- 6 給付規則與判準 · calculation_rule_versions　理算規則版本
create table calculation_rule_versions (
    rule_version_id uuid not null,
    rule_code text not null,
    version_code text not null,
    valid_from date not null,
    valid_until date,
    recorded_at timestamptz not null,
    artifact_ref text not null,
    primary key (rule_version_id),
    unique (rule_code, version_code),
    check (btrim(rule_code) <> ''),
    check (btrim(version_code) <> ''),
    check (btrim(artifact_ref) <> ''),
    check (artifact_ref ~ '^sha256:[0-9a-f]{64}$'),
    check (valid_until > valid_from)
);

-- 6 給付規則與判準 · benefit_rules　保險給付規則
create table benefit_rules (
    coverage_id uuid not null,
    benefit_ref text not null,
    rule_version_id uuid not null,
    primary key (coverage_id, benefit_ref, rule_version_id),
    foreign key (rule_version_id) references calculation_rule_versions (rule_version_id) on delete restrict,
    foreign key (coverage_id, benefit_ref) references coverage_benefits (coverage_id, benefit_ref) on delete restrict,
    check (btrim(benefit_ref) <> '')
);

-- 6 給付規則與判準 · rule_modifiers　規則包修改條款
create table rule_modifiers (
    rule_version_id uuid not null,
    modifier_id uuid not null,
    primary key (rule_version_id, modifier_id),
    foreign key (rule_version_id) references calculation_rule_versions (rule_version_id) on delete restrict,
    foreign key (modifier_id) references policy_coverages (coverage_id) on delete restrict
);

-- 6 給付規則與判準 · benefit_criteria　給付要件
create table benefit_criteria (
    coverage_id uuid not null,
    benefit_ref text not null check (btrim(benefit_ref) <> ''),
    criterion_ref text not null check (btrim(criterion_ref) <> ''),
    primary key (coverage_id,benefit_ref,criterion_ref),
    foreign key (coverage_id,benefit_ref) references coverage_benefits (coverage_id,benefit_ref) on delete restrict
);

-- 6 給付規則與判準 · criterion_outcomes　判準允許結果
create table criterion_outcomes (
    criterion_ref text not null check (btrim(criterion_ref) <> ''),
    result_code text not null check (btrim(result_code) <> ''),
    primary key (criterion_ref,result_code)
);

-- 6 給付規則與判準 · benefit_coordination_rules　給付項目協調規則
create table benefit_coordination_rules (
    coverage_id uuid not null,
    benefit_ref text not null,
    rule_version_id uuid not null,
    mode_code text not null check (mode_code in ('DIFFERENCE','HIGHEST','EXCLUSIVE','TERMINATED')),
    primary key (coverage_id,benefit_ref,rule_version_id),
    foreign key (coverage_id,benefit_ref,rule_version_id) references benefit_rules (coverage_id,benefit_ref,rule_version_id)
);

-- 6 給付規則與判準 · benefit_dependencies　給付項目間的扣抵與互斥
create table benefit_dependencies (
    coverage_id uuid not null,
    benefit_ref text not null,
    rule_version_id uuid not null,
    source_coverage_id uuid not null,
    source_benefit_ref text not null,
    primary key (coverage_id,benefit_ref,rule_version_id,source_coverage_id,source_benefit_ref),
    foreign key (coverage_id,benefit_ref,rule_version_id) references benefit_coordination_rules (coverage_id,benefit_ref,rule_version_id),
    foreign key (source_coverage_id,source_benefit_ref) references coverage_benefits (coverage_id,benefit_ref),
    check ((coverage_id,benefit_ref)<>(source_coverage_id,source_benefit_ref))
);

-- 6 給付規則與判準 · benefit_deadline_rules　給付期限規則
create table benefit_deadline_rules (
    coverage_id uuid not null,
    benefit_ref text not null check (btrim(benefit_ref) <> ''),
    rule_ref text not null check (btrim(rule_ref) <> ''),
    primary key (coverage_id,benefit_ref,rule_ref),
    foreign key (coverage_id,benefit_ref) references coverage_benefits (coverage_id,benefit_ref) on delete restrict
);

-- 6 給付規則與判準 · required_reviews　必要覆核
create table required_reviews (
    rule_version_id uuid not null,
    stage_code text not null,
    primary key (rule_version_id, stage_code),
    foreign key (rule_version_id) references calculation_rule_versions (rule_version_id) on delete restrict,
    check (btrim(stage_code) <> '')
);

-- 6 給付規則與判準 · expense_caps　純實支給付項目
create table expense_caps (
    coverage_id uuid not null,
    benefit_ref text not null check (btrim(benefit_ref) <> ''),
    primary key (coverage_id,benefit_ref),
    foreign key (coverage_id,benefit_ref) references coverage_benefits (coverage_id,benefit_ref) on delete restrict
);

-- 7 限額設定 · limit_programs　限額制度
create table limit_programs (
    program_ref text not null,
    scope_kind text not null,
    unit_code text not null,
    currency_code text,
    mode_code text not null,
    primary key (program_ref),
    check (btrim(program_ref) <> ''),
    check (btrim(scope_kind) <> ''),
    check (btrim(unit_code) <> ''),
    check (btrim(currency_code) <> ''),
    check (btrim(mode_code) <> ''),
    check (mode_code in ('NET','RULE') and (mode_code<>'NET' or unit_code='AMOUNT')),
    check ((unit_code='AMOUNT')=(currency_code is not null))
);

-- 7 限額設定 · coverage_limits　給付適用限額
create table coverage_limits (
    coverage_id uuid not null,
    benefit_ref text not null,
    program_ref text not null,
    primary key (coverage_id, benefit_ref, program_ref),
    foreign key (program_ref) references limit_programs (program_ref) on delete restrict,
    foreign key (coverage_id, benefit_ref) references coverage_benefits (coverage_id, benefit_ref) on delete restrict,
    check (btrim(benefit_ref) <> ''),
    check (btrim(program_ref) <> '')
);

-- 8 受理與分案 · claim_submissions　理賠申請
create table claim_submissions (
    submission_id uuid not null,
    received_at timestamptz not null,
    lock_version bigint not null default 1,
    primary key (submission_id),
    check (lock_version >= 1)
);

-- 8 受理與分案 · submission_items　理賠請求項目
create table submission_items (
    item_id uuid not null,
    submission_id uuid not null,
    request_code text,
    lock_version bigint not null default 1,
    primary key (item_id),
    foreign key (submission_id) references claim_submissions (submission_id) on delete restrict,
    check (btrim(request_code) <> ''),
    check (lock_version >= 1)
);

-- 8 受理與分案 · item_parties　請求項目關係人
create table item_parties (
    item_id uuid not null,
    party_id uuid not null,
    role_code text not null,
    primary key (item_id, party_id, role_code),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (btrim(role_code) <> '')
);

-- 8 受理與分案 · item_evidence　請求項目憑據
create table item_evidence (
    item_id uuid not null,
    evidence_id uuid not null,
    primary key (item_id, evidence_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 8 受理與分案 · policy_claims　理賠案件
create table policy_claims (
    claim_id uuid not null,
    policy_version_ref text not null,
    currency_code text not null,
    lock_version bigint not null default 1,
    primary key (claim_id),
    foreign key (policy_version_ref) references policy_versions (policy_version_ref) on delete restrict,
    check (btrim(policy_version_ref) <> ''),
    check (btrim(currency_code) <> ''),
    check (lock_version >= 1)
);

-- 8 受理與分案 · claim_item_assignments　請求項目分案
create table claim_item_assignments (
    claim_id uuid not null,
    item_id uuid not null,
    assigned_at timestamptz not null,
    primary key (claim_id, item_id),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (item_id) references submission_items (item_id) on delete restrict
);

-- 8 受理與分案 · claim_links　案件關聯
create table claim_links (
    claim_id uuid not null,
    related_id uuid not null,
    link_code text not null,
    primary key (claim_id, related_id),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (related_id) references policy_claims (claim_id) on delete restrict,
    check (btrim(link_code) <> ''),
    check (claim_id<>related_id and link_code in ('SPLIT','MERGE','TRANSFER'))
);

-- 8 受理與分案 · claim_identities　案件採用身分查證
create table claim_identities (
    claim_id uuid not null,
    identity_entry_id uuid not null,
    reviewed_at timestamptz not null,
    primary key (claim_id, identity_entry_id, reviewed_at),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (identity_entry_id, reviewed_at) references identity_reviews (identity_entry_id, reviewed_at) on delete restrict
);

-- 8 受理與分案 · claim_targets　案件比對對象
create table claim_targets (
    claim_id uuid not null,
    subject_id uuid not null,
    primary key (claim_id, subject_id),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict
);

-- 8 受理與分案 · claim_events　案件狀態異動
create table claim_events (
    claim_id uuid not null,
    event_no integer not null,
    state_code text not null,
    occurred_at timestamptz not null,
    actor_ref text not null,
    reason text,
    primary key (claim_id, event_no),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    check (btrim(state_code) <> ''),
    check (btrim(actor_ref) <> ''),
    check (btrim(reason) <> ''),
    check (event_no > 0)
);

-- 9 事故與成因 · incidents　申報事故
create table incidents (
    incident_id uuid not null,
    reported_on_date date not null,
    lock_version bigint not null default 1,
    primary key (incident_id),
    check (lock_version >= 1)
);

-- 7 限額設定 · limit_scopes　限額歸屬範圍
create table limit_scopes (
    scope_ref text not null,
    scope_kind text not null,
    party_id uuid,
    incident_id uuid,
    subject_id uuid,
    primary key (scope_ref),
    foreign key (party_id) references parties (party_id) on delete restrict,
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
    check (btrim(scope_ref) <> ''),
    check (btrim(scope_kind) <> ''),
    check (num_nonnulls(party_id,incident_id,subject_id)<=1),
    check ((scope_kind='PERSON')=(party_id is not null)),
    check ((scope_kind='INCIDENT')=(incident_id is not null)),
    check ((scope_kind='SUBJECT')=(subject_id is not null))
);

-- 7 限額設定 · limit_accounts　限額帳戶
create table limit_accounts (
    account_ref text not null,
    program_ref text not null,
    scope_ref text not null,
    valid_from date not null,
    valid_until date not null,
    ceiling numeric(22,4) not null,
    primary key (account_ref),
    unique (program_ref, scope_ref, valid_from),
    foreign key (program_ref) references limit_programs (program_ref) on delete restrict,
    foreign key (scope_ref) references limit_scopes (scope_ref) on delete restrict,
    check (btrim(account_ref) <> ''),
    check (btrim(program_ref) <> ''),
    check (btrim(scope_ref) <> ''),
    check (ceiling <> 'NaN'::numeric),
    check (valid_until>valid_from and ceiling>0)
);

-- 9 事故與成因 · incident_parties　事故關係人
create table incident_parties (
    incident_party_id uuid not null,
    incident_id uuid not null,
    party_id uuid not null,
    lock_version bigint not null default 1,
    primary key (incident_party_id),
    unique (incident_id, party_id),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (lock_version >= 1)
);

-- 9 事故與成因 · incident_roles　事故角色
create table incident_roles (
    incident_party_id uuid not null,
    role_code text not null,
    primary key (incident_party_id, role_code),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(role_code) <> '')
);

-- 9 事故與成因 · incident_categories　事故類別
create table incident_categories (
    incident_id uuid not null,
    category_code text not null,
    primary key (incident_id, category_code),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    check (btrim(category_code) <> '')
);

-- 9 事故與成因 · incident_causes　事故原因
create table incident_causes (
    incident_id uuid not null,
    cause_code text not null,
    primary key (incident_id, cause_code),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    check (btrim(cause_code) <> '')
);

-- 9 事故與成因 · item_incidents　請求項目與事故
create table item_incidents (
    item_id uuid not null,
    incident_id uuid not null,
    primary key (item_id, incident_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (incident_id) references incidents (incident_id) on delete restrict
);

-- 9 事故與成因 · incident_links　事故關聯
create table incident_links (
    prior_id uuid not null,
    subsequent_id uuid not null,
    primary key (prior_id, subsequent_id),
    foreign key (prior_id) references incidents (incident_id) on delete restrict,
    foreign key (subsequent_id) references incidents (incident_id) on delete restrict,
    check (prior_id <> subsequent_id)
);

-- 9 事故與成因 · incident_revisions　事故版本
create table incident_revisions (
    revision_id uuid not null,
    incident_id uuid not null,
    effective_on date not null,
    recorded_at timestamptz not null,
    primary key (revision_id),
    unique (incident_id, recorded_at),
    foreign key (incident_id) references incidents (incident_id) on delete restrict
);

-- 9 事故與成因 · revision_causes　事故版本原因
create table revision_causes (
    revision_id uuid not null,
    cause_code text not null,
    primary key (revision_id, cause_code),
    foreign key (revision_id) references incident_revisions (revision_id) on delete restrict,
    check (btrim(cause_code) <> '')
);

-- 9 事故與成因 · revision_evidence　事故版本憑據
create table revision_evidence (
    revision_id uuid not null,
    evidence_id uuid not null,
    primary key (revision_id, evidence_id),
    foreign key (revision_id) references incident_revisions (revision_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 10 審理單元與派案 · benefit_occurrences　給付審理事由
create table benefit_occurrences (
    claim_id uuid not null,
    coverage_id uuid not null,
    benefit_ref text not null,
    subject_id uuid not null,
    occurrence_ref text not null,
    basis_id uuid not null,
    primary key (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (basis_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (coverage_id, benefit_ref, subject_id) references benefit_subjects (coverage_id, benefit_ref, subject_id) on delete restrict,
    check (btrim(benefit_ref) <> ''),
    check (btrim(occurrence_ref) <> '')
);

-- 10 審理單元與派案 · claim_review_units　理賠審理單元
create table claim_review_units (
    review_unit_id uuid not null,
    claim_id uuid not null,
    coverage_id uuid not null,
    subject_id uuid not null,
    benefit_ref text not null,
    occurrence_ref text not null,
    lock_version bigint not null default 1,
    primary key (review_unit_id),
    unique (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref) references benefit_occurrences (claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref) on delete restrict,
    check (btrim(benefit_ref) <> ''),
    check (btrim(occurrence_ref) <> ''),
    check (lock_version >= 1)
);

-- 10 審理單元與派案 · item_review_units　請求與審理單元
create table item_review_units (
    item_id uuid not null,
    review_unit_id uuid not null,
    primary key (item_id, review_unit_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

-- 10 審理單元與派案 · review_unit_claimants　理賠請求人
create table review_unit_claimants (
    review_unit_id uuid not null,
    party_id uuid not null,
    primary key (review_unit_id),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict
);

-- 10 審理單元與派案 · review_unit_incidents　審理單元與事故
create table review_unit_incidents (
    review_unit_id uuid not null,
    incident_id uuid not null,
    primary key (review_unit_id, incident_id),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (incident_id) references incidents (incident_id) on delete restrict
);

-- 10 審理單元與派案 · affected_parties　第三人傷者
create table affected_parties (
    review_unit_id uuid not null,
    incident_party_id uuid not null,
    primary key (review_unit_id,incident_party_id),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict
);

-- 10 審理單元與派案 · benefit_due_events　到期給付基準
create table benefit_due_events (
    review_unit_id uuid not null,
    due_on date not null,
    party_id uuid not null,
    lock_version bigint not null default 1,
    primary key (review_unit_id),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (lock_version >= 1)
);

-- 10 審理單元與派案 · claim_unit_assignments　案件承辦單位
create table claim_unit_assignments (
    claim_id uuid not null,
    duty_code text not null,
    effective_at timestamptz not null,
    recorded_at timestamptz not null,
    unit_id uuid,
    primary key (claim_id, duty_code, effective_at, recorded_at),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (unit_id) references organization_units (unit_id) on delete restrict,
    check (btrim(duty_code) <> '')
);

-- 10 審理單元與派案 · review_unit_events　審理單元狀態異動
create table review_unit_events (
    review_unit_id uuid not null,
    event_no integer not null,
    state_code text not null,
    occurred_at timestamptz not null,
    actor_ref text not null,
    reason text,
    reopen_kind text,
    check ((state_code='REOPENED')=(reopen_kind is not null) and reopen_kind in ('ADMIN','REASSESS')),
    primary key (review_unit_id, event_no),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    check (btrim(state_code) <> ''),
    check (btrim(actor_ref) <> ''),
    check (btrim(reason) <> ''),
    check (event_no > 0)
);

-- 10 審理單元與派案 · review_unit_scopes　審理單元限額歸屬
create table review_unit_scopes (
    review_unit_id uuid not null,
    program_ref text not null,
    scope_ref text not null,
    evidence_id uuid not null,
    primary key (review_unit_id, program_ref),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (program_ref) references limit_programs (program_ref) on delete restrict,
    foreign key (scope_ref) references limit_scopes (scope_ref) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    check (btrim(program_ref) <> ''),
    check (btrim(scope_ref) <> '')
);

-- 11 承保效力與資格 · coverage_assessments　承保比對結果
create table coverage_assessments (
    claim_id uuid not null,
    item_id uuid not null,
    assessed_at timestamptz not null,
    result_code text not null,
    reviewer_ref text not null,
    reason text,
    primary key (claim_id, item_id, assessed_at),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    check (btrim(result_code) <> ''),
    check (btrim(reviewer_ref) <> ''),
    check (btrim(reason) <> ''),
    check (result_code in ('PENDING','MATCHED','NOT_INSURED','OUT_OF_PERIOD','SUBJECT_NOT_COVERED','DUPLICATE','WITHDRAWN','TRANSFERRED')),
    check (result_code in ('PENDING','MATCHED') or reason is not null)
);

-- 11 承保效力與資格 · member_eligibility　成員承保資格
create table member_eligibility (
    review_unit_id uuid not null,
    party_id uuid not null,
    covered_from date,
    covered_until date,
    lock_version bigint not null default 1,
    primary key (review_unit_id),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (covered_until is null or (covered_from is not null and covered_until > covered_from)),
    check (lock_version >= 1)
);

-- 11 承保效力與資格 · member_eligibility_evidence　成員資格憑據
create table member_eligibility_evidence (
    review_unit_id uuid not null,
    evidence_id uuid not null,
    primary key (review_unit_id, evidence_id),
    foreign key (review_unit_id) references member_eligibility (review_unit_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 12 補件與給付期限 · document_requirements　理賠應備文件
create table document_requirements (
    requirement_id uuid not null,
    review_unit_id uuid not null,
    requirement_ref text not null check (btrim(requirement_ref)<>''),
    requested_at timestamptz not null,
    primary key (requirement_id),
    unique (review_unit_id,requirement_ref),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

-- 12 補件與給付期限 · requirement_assessments　文件需求審查
create table requirement_assessments (
    finding_id uuid not null,
    requirement_id uuid not null,
    assessed_at timestamptz not null,
    result_code text not null check (result_code in ('MISSING','MET','SUBSTITUTE','WAIVED')),
    reviewer_ref text not null check (btrim(reviewer_ref)<>''),
    primary key (finding_id),
    unique (requirement_id,assessed_at),
    foreign key (requirement_id) references document_requirements (requirement_id) on delete restrict
);

-- 12 補件與給付期限 · requirement_evidence　文件審查憑據
create table requirement_evidence (
    finding_id uuid not null,
    evidence_id uuid not null,
    primary key (finding_id,evidence_id),
    foreign key (finding_id) references requirement_assessments (finding_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 12 補件與給付期限 · completeness_assessments　文件齊備認定
create table completeness_assessments (
    completeness_id uuid not null,
    review_unit_id uuid not null,
    assessed_at timestamptz not null,
    complete_on date,
    assessor_ref text not null check (btrim(assessor_ref)<>''),
    primary key (completeness_id),
    unique (review_unit_id,assessed_at),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

-- 12 補件與給付期限 · claim_deadlines　理賠期限
create table claim_deadlines (
    deadline_id uuid not null,
    completeness_id uuid not null,
    rule_ref text not null check (btrim(rule_ref) <> ''),
    purpose text not null check (purpose in ('REVIEW','PAYMENT')),
    due_on date not null,
    starts_on date not null,
    assessed_at timestamptz not null,
    assessor_ref text not null check (btrim(assessor_ref) <> ''),
    primary key (deadline_id),
    unique (completeness_id,purpose,assessed_at),
    foreign key (completeness_id) references completeness_assessments (completeness_id) on delete restrict,
    check (starts_on>=due_on)
);

-- 12 補件與給付期限 · deadline_evidence　期限認定憑據
create table deadline_evidence (
    deadline_id uuid not null,
    evidence_id uuid not null,
    primary key (deadline_id,evidence_id),
    foreign key (deadline_id) references claim_deadlines (deadline_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 13 準備金 · reserve_categories　準備金類別
create table reserve_categories (
    category_code text not null,
    cost_type text not null,
    primary key (category_code),
    check (btrim(category_code) <> ''),
    check (btrim(cost_type) <> ''),
    check (cost_type in ('INDEMNITY','EXPENSE'))
);

-- 13 準備金 · claim_reserve_lines　個案賠款準備金明細
create table claim_reserve_lines (
    reserve_line_id uuid not null,
    review_unit_id uuid not null,
    category_code text not null,
    primary key (reserve_line_id),
    unique (review_unit_id, category_code),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (category_code) references reserve_categories (category_code) on delete restrict,
    check (btrim(category_code) <> '')
);

-- 13 準備金 · reserve_movements　準備金異動
create table reserve_movements (
    posting_ref text not null,
    reserve_line_id uuid not null,
    posted_on date not null,
    delta_amount numeric(22,4) not null,
    primary key (posting_ref),
    foreign key (reserve_line_id) references claim_reserve_lines (reserve_line_id) on delete restrict,
    check (btrim(posting_ref) <> ''),
    check (delta_amount <> 'NaN'::numeric),
    check (delta_amount <> 0)
);

-- 13 準備金 · reserve_reversals　準備金沖正
create table reserve_reversals (
    original_ref text not null,
    reversing_ref text not null,
    primary key (original_ref),
    unique (reversing_ref),
    foreign key (original_ref) references reserve_movements (posting_ref) on delete restrict,
    foreign key (reversing_ref) references reserve_movements (posting_ref) on delete restrict,
    check (btrim(original_ref) <> ''),
    check (btrim(reversing_ref) <> ''),
    check (original_ref <> reversing_ref)
);

-- 14 專項查證 · death_findings　身故查證
create table death_findings (
    incident_party_id uuid not null,
    checked_at timestamptz not null,
    finding_code text not null,
    primary key (incident_party_id, checked_at),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(finding_code) <> ''),
    check (finding_code in ('REPORTED','CERTIFIED','DECLARED','REVOKED'))
);

-- 14 專項查證 · death_finding_evidence　身故查證憑據
create table death_finding_evidence (
    incident_party_id uuid not null,
    checked_at timestamptz not null,
    evidence_id uuid not null,
    primary key (incident_party_id, checked_at, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (incident_party_id, checked_at) references death_findings (incident_party_id, checked_at) on delete restrict
);

-- 14 專項查證 · functional_findings　失能及長照認定
create table functional_findings (
    finding_id uuid not null,
    incident_party_id uuid not null,
    criterion_ref text not null,
    result_code text not null,
    effective_on date not null,
    primary key (finding_id),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(criterion_ref) <> ''),
    check (btrim(result_code) <> '')
);

-- 14 專項查證 · functional_finding_evidence　失能及長照認定憑據
create table functional_finding_evidence (
    finding_id uuid not null,
    evidence_id uuid not null,
    primary key (finding_id, evidence_id),
    foreign key (finding_id) references functional_findings (finding_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 14 專項查證 · survival_checks　生存查證
create table survival_checks (
    check_id uuid not null,
    party_id uuid not null,
    as_of_date date not null,
    result_code text not null,
    primary key (check_id),
    foreign key (party_id) references persons (party_id) on delete restrict,
    check (btrim(result_code) <> ''),
    check (result_code in ('ALIVE','DECEASED','UNVERIFIED'))
);

-- 14 專項查證 · survival_check_evidence　生存查證憑據
create table survival_check_evidence (
    check_id uuid not null,
    evidence_id uuid not null,
    primary key (check_id, evidence_id),
    foreign key (check_id) references survival_checks (check_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 15 診療及臨床事實 · medical_encounters　就醫紀錄
create table medical_encounters (
    encounter_id uuid not null,
    incident_party_id uuid not null,
    encounter_type text not null,
    facility_ref text,
    started_on date not null,
    ended_on date,
    lock_version bigint not null default 1,
    primary key (encounter_id),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(encounter_type) <> ''),
    check (encounter_type in ('INPATIENT','EMERGENCY','OUTPATIENT','OTHER')),
    check (btrim(facility_ref) <> ''),
    check (ended_on >= started_on),
    check (lock_version >= 1)
);

-- 15 診療及臨床事實 · ward_segments　病房區段
create table ward_segments (
    encounter_id uuid not null,
    started_at timestamptz not null,
    ended_at timestamptz,
    ward_code text not null,
    lock_version bigint not null default 1,
    primary key (encounter_id, started_at),
    foreign key (encounter_id) references medical_encounters (encounter_id) on delete restrict,
    check (btrim(ward_code) <> ''),
    check (ended_at > started_at),
    check (lock_version >= 1)
);

-- 15 診療及臨床事實 · item_stays　請求項目與住院
create table item_stays (
    item_id uuid not null,
    encounter_id uuid not null,
    primary key (item_id, encounter_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (encounter_id) references medical_encounters (encounter_id) on delete restrict
);

-- 15 診療及臨床事實 · diagnoses　診斷
create table diagnoses (
    incident_party_id uuid not null,
    diagnosis_code text not null,
    confirmed_on date not null,
    primary key (incident_party_id, diagnosis_code, confirmed_on),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(diagnosis_code) <> '')
);

-- 15 診療及臨床事實 · diagnosis_evidence　診斷憑據
create table diagnosis_evidence (
    incident_party_id uuid not null,
    diagnosis_code text not null,
    confirmed_on date not null,
    evidence_id uuid not null,
    primary key (incident_party_id, diagnosis_code, confirmed_on, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (incident_party_id, diagnosis_code, confirmed_on) references diagnoses (incident_party_id, diagnosis_code, confirmed_on) on delete restrict,
    check (btrim(diagnosis_code) <> '')
);

-- 15 診療及臨床事實 · diagnosis_versions　診斷版本
create table diagnosis_versions (
    fact_version_id uuid not null,
    fact_ref text not null check (btrim(fact_ref)<>''),
    incident_party_id uuid not null,
    diagnosis_code text not null,
    confirmed_on date not null,
    recorded_at timestamptz not null,
    state_code text not null check (state_code in ('ASSERTED','WITHDRAWN')),
    primary key (fact_version_id),
    unique (fact_ref,recorded_at),
    foreign key (incident_party_id,diagnosis_code,confirmed_on) references diagnoses (incident_party_id,diagnosis_code,confirmed_on) on delete restrict
);

-- 15 診療及臨床事實 · diagnosis_sources　診斷版本來源
create table diagnosis_sources (
    fact_version_id uuid not null,
    evidence_id uuid not null,
    primary key (fact_version_id,evidence_id),
    foreign key (fact_version_id) references diagnosis_versions (fact_version_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 15 診療及臨床事實 · procedures　手術及處置
create table procedures (
    procedure_id uuid not null,
    incident_party_id uuid not null,
    procedure_code text not null,
    performed_on date not null,
    lock_version bigint not null default 1,
    primary key (procedure_id),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(procedure_code) <> ''),
    check (lock_version >= 1)
);

-- 15 診療及臨床事實 · assessments　臨床評估
create table assessments (
    assessment_id uuid not null,
    incident_party_id uuid not null,
    assessed_on date not null,
    lock_version bigint not null default 1,
    primary key (assessment_id),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (lock_version >= 1)
);

-- 15 診療及臨床事實 · assessment_metrics　量表指標
create table assessment_metrics (
    instrument_code text not null,
    version_code text not null,
    metric_code text not null,
    primary key (instrument_code, version_code, metric_code),
    check (btrim(instrument_code) <> ''),
    check (btrim(version_code) <> ''),
    check (btrim(metric_code) <> '')
);

-- 15 診療及臨床事實 · assessment_results　量測結果
create table assessment_results (
    assessment_id uuid not null,
    instrument_code text not null,
    version_code text not null,
    metric_code text not null,
    measured_value numeric(16,6) not null,
    lock_version bigint not null default 1,
    primary key (assessment_id, instrument_code, version_code, metric_code),
    foreign key (assessment_id) references assessments (assessment_id) on delete restrict,
    foreign key (instrument_code, version_code, metric_code) references assessment_metrics (instrument_code, version_code, metric_code) on delete restrict,
    check (btrim(instrument_code) <> ''),
    check (btrim(version_code) <> ''),
    check (btrim(metric_code) <> ''),
    check (measured_value <> 'NaN'::numeric),
    check (lock_version >= 1)
);

-- 16 收據與費用歸屬 · medical_receipts　醫療收據
create table medical_receipts (
    receipt_ref text not null,
    incident_party_id uuid not null,
    currency_code text not null,
    lock_version bigint not null default 1,
    primary key (receipt_ref),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(receipt_ref) <> ''),
    check (btrim(currency_code) <> ''),
    check (lock_version >= 1)
);

-- 16 收據與費用歸屬 · receipt_lines　收據明細
create table receipt_lines (
    receipt_ref text not null,
    line_no integer not null,
    reported_care_code text,
    expense_code text not null,
    self_paid numeric(22,4) not null,
    lock_version bigint not null default 1,
    primary key (receipt_ref, line_no),
    foreign key (receipt_ref) references medical_receipts (receipt_ref) on delete restrict,
    check (btrim(receipt_ref) <> ''),
    check (btrim(reported_care_code) <> ''),
    check (btrim(expense_code) <> ''),
    check (self_paid <> 'NaN'::numeric),
    check (line_no > 0),
    check (self_paid >= 0),
    check (reported_care_code in ('INPATIENT','OUTPATIENT','EMERGENCY','OTHER')),
    check (lock_version >= 1)
);

-- 16 收據與費用歸屬 · receipt_line_encounters　收據明細與就醫
create table receipt_line_encounters (
    receipt_ref text not null,
    line_no integer not null,
    encounter_id uuid not null,
    primary key (receipt_ref, line_no, encounter_id),
    foreign key (encounter_id) references medical_encounters (encounter_id) on delete restrict,
    foreign key (receipt_ref, line_no) references receipt_lines (receipt_ref, line_no) on delete restrict,
    check (btrim(receipt_ref) <> '')
);

-- 16 收據與費用歸屬 · item_receipt_lines　請求項目與收據明細
create table item_receipt_lines (
    item_id uuid not null,
    receipt_ref text not null,
    line_no integer not null,
    primary key (item_id, receipt_ref, line_no),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (receipt_ref, line_no) references receipt_lines (receipt_ref, line_no) on delete restrict,
    check (btrim(receipt_ref) <> '')
);

-- 16 收據與費用歸屬 · expense_splits　費用分攤
create table expense_splits (
    receipt_ref text not null,
    line_no integer not null,
    encounter_id uuid not null,
    amount numeric(22,4) not null,
    primary key (receipt_ref, line_no, encounter_id),
    foreign key (receipt_ref, line_no, encounter_id) references receipt_line_encounters (receipt_ref, line_no, encounter_id) on delete restrict,
    check (btrim(receipt_ref) <> ''),
    check (amount <> 'NaN'::numeric),
    check (amount > 0)
);

-- 17 損失與責任 · losses　損失
create table losses (
    loss_id uuid not null,
    incident_party_id uuid not null,
    object_id uuid,
    loss_kind text not null,
    lock_version bigint not null default 1,
    primary key (loss_id),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    foreign key (object_id) references risk_objects (object_id) on delete restrict,
    check (btrim(loss_kind) <> ''),
    check (loss_kind <> 'PROPERTY' or object_id is not null),
    check (lock_version >= 1)
);

-- 17 損失與責任 · item_losses　請求項目與損失
create table item_losses (
    item_id uuid not null,
    loss_id uuid not null,
    primary key (item_id, loss_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (loss_id) references losses (loss_id) on delete restrict
);

-- 17 損失與責任 · review_unit_losses　審理單元與損失
create table review_unit_losses (
    review_unit_id uuid not null,
    loss_id uuid not null,
    primary key (review_unit_id, loss_id),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (loss_id) references losses (loss_id) on delete restrict
);

-- 18 給付要件認定 · assessment_cases　給付要件認定標的
create table assessment_cases (
    assessment_case_id uuid not null,
    review_unit_id uuid not null,
    criterion_ref text not null check (btrim(criterion_ref)<>''),
    assessment_ref text not null check (btrim(assessment_ref)<>''),
    primary key (assessment_case_id),
    unique (review_unit_id,criterion_ref,assessment_ref),
    foreign key (review_unit_id) references claim_review_units (review_unit_id)
);

-- 18 給付要件認定 · benefit_eligibility_assessments　保險給付要件認定
create table benefit_eligibility_assessments (
    determination_id uuid not null,
    assessment_case_id uuid not null,
    effective_on date not null,
    result_code text not null check (btrim(result_code)<>''),
    assessed_at timestamptz not null,
    assessor_ref text not null check (btrim(assessor_ref)<>''),
    primary key (determination_id),
    foreign key (assessment_case_id) references assessment_cases (assessment_case_id)
);

-- 18 給付要件認定 · assessment_relations　認定前後關係
create table assessment_relations (
    previous_id uuid not null,
    replacement_id uuid not null,
    relation_type text not null check (relation_type in ('PROGRESSION','CORRECTION','CONFIRMATION','REVOCATION','REASSESSMENT','COMPARISON')),
    reason text not null check (btrim(reason)<>''),
    primary key (previous_id,replacement_id),
    foreign key (previous_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
    foreign key (replacement_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
    check (previous_id<>replacement_id)
);

-- 18 給付要件認定 · assessment_evidence　給付要件認定憑據
create table assessment_evidence (
    determination_id uuid not null,
    evidence_id uuid not null,
    primary key (determination_id,evidence_id),
    foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 18 給付要件認定 · assessment_diagnoses　採信診斷
create table assessment_diagnoses (
    determination_id uuid not null,
    fact_version_id uuid not null,
    primary key (determination_id,fact_version_id),
    foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
    foreign key (fact_version_id) references diagnosis_versions (fact_version_id) on delete restrict
);

-- 18 給付要件認定 · assessment_procedures　採信手術
create table assessment_procedures (
    determination_id uuid not null,
    procedure_id uuid not null,
    primary key (determination_id,procedure_id),
    foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
    foreign key (procedure_id) references procedures (procedure_id) on delete restrict
);

-- 18 給付要件認定 · assessment_observations　採信量測
create table assessment_observations (
    determination_id uuid not null,
    assessment_id uuid not null,
    instrument_code text not null check (btrim(instrument_code) <> ''),
    version_code text not null check (btrim(version_code) <> ''),
    metric_code text not null check (btrim(metric_code) <> ''),
    primary key (determination_id,assessment_id,instrument_code,version_code,metric_code),
    foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict,
    foreign key (assessment_id) references assessments (assessment_id) on delete restrict,
    foreign key (assessment_id,instrument_code,version_code,metric_code) references assessment_results (assessment_id,instrument_code,version_code,metric_code) on delete restrict
);

-- 19 理算基準與採信 · claim_calculations　理賠理算
create table claim_calculations (
    run_id uuid not null,
    review_unit_id uuid not null,
    rule_version_id uuid not null,
    basis_on date not null,
    knowledge_at timestamptz not null,
    calculated_at timestamptz not null,
    snapshot_id uuid not null,
    prepared_by text not null,
    primary key (run_id),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (rule_version_id) references calculation_rule_versions (rule_version_id) on delete restrict,
    foreign key (snapshot_id) references evidence_records (evidence_id) on delete restrict,
    check (knowledge_at <= calculated_at),
    check (btrim(prepared_by) <> '')
);

-- 5 團險與方案 · group_exclusions　團險資格排除
create table group_exclusions (
    run_id uuid not null,
    reason text not null,
    primary key (run_id),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    check (btrim(reason) <> '')
);

-- 19 理算基準與採信 · run_basis_dates　理算基準日
create table run_basis_dates (
    run_id uuid not null,
    purpose text not null,
    basis_on date not null,
    evidence_id uuid not null,
    primary key (run_id, purpose, basis_on),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    check (btrim(purpose) <> '')
);

-- 19 理算基準與採信 · run_terms　修改條款判斷
create table run_terms (
    run_id uuid not null,
    modifier_id uuid not null,
    result_code text not null,
    reason text,
    primary key (run_id, modifier_id),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (modifier_id) references policy_coverages (coverage_id) on delete restrict,
    check (btrim(result_code) <> ''),
    check (btrim(reason) <> ''),
    check (result_code in ('APPLIED','EXCLUDED') and (result_code='APPLIED' or reason is not null))
);

-- 19 理算基準與採信 · run_group_basis　團險理算依據
create table run_group_basis (
    run_id uuid not null,
    assignment_id uuid not null,
    enrollment_id uuid not null,
    primary key (run_id),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (assignment_id) references party_assignments (assignment_id) on delete restrict,
    foreign key (enrollment_id) references group_enrollments (enrollment_id) on delete restrict
);

-- 19 理算基準與採信 · run_identities　理算採用身分查證
create table run_identities (
    run_id uuid not null,
    identity_entry_id uuid not null,
    reviewed_at timestamptz not null,
    primary key (run_id, identity_entry_id, reviewed_at),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (identity_entry_id, reviewed_at) references identity_reviews (identity_entry_id, reviewed_at) on delete restrict
);

-- 19 理算基準與採信 · run_incidents　理算採用事故
create table run_incidents (
    run_id uuid not null,
    revision_id uuid not null,
    primary key (run_id, revision_id),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (revision_id) references incident_revisions (revision_id) on delete restrict
);

-- 19 理算基準與採信 · run_evidence　理算憑據
create table run_evidence (
    run_id uuid not null,
    evidence_id uuid not null,
    primary key (run_id, evidence_id),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 19 理算基準與採信 · run_assessments　理算採信認定
create table run_assessments (
    basis_role text not null check (basis_role in ('CURRENT','PRIOR','BASELINE','COMPARATIVE')),
    run_id uuid not null,
    determination_id uuid not null,
    primary key (run_id,determination_id),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (determination_id) references benefit_eligibility_assessments (determination_id) on delete restrict
);

-- 20 理算與前項給付 · calculation_inputs　理算輸入
create table calculation_inputs (
    run_id uuid not null,
    input_code text not null,
    item_no integer not null,
    number_value numeric(28,10),
    code_value text,
    primary key (run_id, input_code, item_no),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    check (btrim(input_code) <> ''),
    check (number_value <> 'NaN'::numeric),
    check (btrim(code_value) <> ''),
    check (item_no > 0),
    check ((number_value is null) <> (code_value is null))
);

-- 20 理算與前項給付 · input_evidence　理算輸入憑據
create table input_evidence (
    run_id uuid not null,
    input_code text not null,
    item_no integer not null,
    evidence_id uuid not null,
    primary key (run_id, input_code, item_no, evidence_id),
    foreign key (run_id, input_code, item_no) references calculation_inputs (run_id, input_code, item_no) on delete restrict,
    foreign key (run_id, evidence_id) references run_evidence (run_id, evidence_id) on delete restrict,
    check (btrim(input_code) <> '')
);

-- 20 理算與前項給付 · calculation_items　理算明細
create table calculation_items (
    run_id uuid not null,
    line_no integer not null,
    component_code text not null,
    amount numeric(22,4) not null,
    primary key (run_id, line_no),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    check (btrim(component_code) <> ''),
    check (amount <> 'NaN'::numeric),
    check (line_no > 0)
);

-- 20 理算與前項給付 · calculation_adjustments　理算調整
create table calculation_adjustments (
    run_id uuid not null,
    adjustment_no integer not null,
    delta_amount numeric(22,4) not null,
    reason text not null,
    actor_ref text not null,
    primary key (run_id, adjustment_no),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    check (delta_amount <> 'NaN'::numeric),
    check (btrim(reason) <> ''),
    check (btrim(actor_ref) <> ''),
    check (adjustment_no > 0 and delta_amount <> 0)
);

-- 20 理算與前項給付 · run_expenses　理算認列費用
create table run_expenses (
    run_id uuid not null,
    receipt_ref text not null,
    line_no integer not null,
    encounter_id uuid not null,
    recognized numeric(22,4) not null,
    primary key (run_id, receipt_ref, line_no, encounter_id),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (receipt_ref, line_no, encounter_id) references expense_splits (receipt_ref, line_no, encounter_id) on delete restrict,
    check (btrim(receipt_ref) <> ''),
    check (recognized <> 'NaN'::numeric),
    check (recognized > 0)
);

-- 20 理算與前項給付 · benefit_eligibility_periods　持續給付資格期間
create table benefit_eligibility_periods (
    run_id uuid not null,
    valid_from date not null,
    valid_until date,
    state_code text not null,
    primary key (run_id, valid_from),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    check (btrim(state_code) <> ''),
    check (state_code in ('FULL','PARTIAL','SUSPENDED')),
    check (valid_until > valid_from)
);

-- 20 理算與前項給付 · run_limits　理算限額用量
create table run_limits (
    run_id uuid not null,
    account_ref text not null,
    target_usage numeric(22,4) not null,
    basis_ref text not null,
    primary key (run_id, account_ref),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (account_ref) references limit_accounts (account_ref) on delete restrict,
    check (btrim(account_ref) <> ''),
    check (target_usage <> 'NaN'::numeric),
    check (target_usage>=0),
    check (btrim(basis_ref) <> '')
);

-- 20 理算與前項給付 · limit_bases　限額分攤依據
create table limit_bases (
    run_id uuid not null,
    program_ref text not null check (btrim(program_ref) <> ''),
    basis_on date not null,
    evidence_id uuid not null,
    source_line text not null check (btrim(source_line) <> ''),
    usage_qty numeric(22,4) not null,
    primary key (run_id,program_ref,evidence_id,source_line),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (program_ref) references limit_programs (program_ref) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    check (usage_qty>=0 and usage_qty<'NaN'::numeric)
);

-- 21 覆核與例外 · review_candidates　候選手術
create table review_candidates (
    claim_id uuid not null,
    coverage_id uuid not null,
    benefit_ref text not null check (btrim(benefit_ref) <> ''),
    procedure_id uuid not null,
    evidence_id uuid not null,
    primary key (claim_id,coverage_id,benefit_ref,procedure_id),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (procedure_id) references procedures (procedure_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (coverage_id,benefit_ref) references coverage_benefits (coverage_id,benefit_ref) on delete restrict
);

-- 21 覆核與例外 · candidate_results　候選手術處理結果
create table candidate_results (
    claim_id uuid not null,
    coverage_id uuid not null,
    benefit_ref text not null check (btrim(benefit_ref) <> ''),
    procedure_id uuid not null,
    review_unit_id uuid,
    reason text check (btrim(reason) <> ''),
    reviewed_at timestamptz not null,
    reviewer_ref text not null check (btrim(reviewer_ref)<>''),
    primary key (claim_id,coverage_id,benefit_ref,procedure_id,reviewed_at),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (procedure_id) references procedures (procedure_id) on delete restrict,
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (claim_id,coverage_id,benefit_ref,procedure_id) references review_candidates (claim_id,coverage_id,benefit_ref,procedure_id) on delete restrict,
    check ((review_unit_id is null)<>(reason is null))
);

-- 21 覆核與例外 · run_reviews　理算覆核
create table run_reviews (
    run_id uuid not null,
    step_no integer not null,
    stage_code text not null,
    actor_ref text not null,
    reviewed_at timestamptz not null,
    authority_ref text not null,
    result_code text not null,
    primary key (run_id, step_no),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    check (btrim(stage_code) <> ''),
    check (btrim(actor_ref) <> ''),
    check (btrim(authority_ref) <> ''),
    check (btrim(result_code) <> ''),
    check (step_no > 0 and result_code in ('AUTHORIZED','RETURNED'))
);

-- 21 覆核與例外 · rule_conclusions　規則建議結果
create table rule_conclusions (
    run_id uuid not null,
    outcome text not null check (outcome in ('APPROVED','PARTIAL','DENIED')),
    evidence_id uuid not null,
    primary key (run_id),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 21 覆核與例外 · decision_exceptions　例外核准
create table decision_exceptions (
    run_id uuid not null,
    approved_code text not null check (approved_code in ('APPROVED','PARTIAL','DENIED')),
    authority_ref text not null check (btrim(authority_ref)<>''),
    reason text not null check (btrim(reason)<>''),
    evidence_id uuid not null,
    primary key (run_id),
    foreign key (run_id) references rule_conclusions (run_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 22 核賠與通知 · claim_decisions　理賠決定
create table claim_decisions (
    decision_id uuid not null,
    cash_entitlement numeric(22,4),
    prior_decision_id uuid,
    run_id uuid not null,
    decided_at timestamptz not null,
    decision_code text not null,
    reason text,
    reviewer_ref text not null,
    primary key (decision_id),
    unique (run_id),
    foreign key (run_id) references claim_calculations (run_id) on delete restrict,
    foreign key (prior_decision_id) references claim_decisions (decision_id) on delete restrict,
    check (cash_entitlement <> 'NaN'::numeric),
    check (cash_entitlement >= 0),
    check (decision_code <> 'DENIED' or coalesce(cash_entitlement,0) = 0),
    check (btrim(decision_code) <> ''),
    check (btrim(reason) <> ''),
    check (btrim(reviewer_ref) <> ''),
    check (decision_code in ('APPROVED','PARTIAL','DENIED')),
    check (decision_code = 'APPROVED' or reason is not null)
);

-- 22 核賠與通知 · decision_evidence　理賠決定憑據
create table decision_evidence (
    decision_id uuid not null,
    evidence_id uuid not null,
    weight_code text not null,
    reason text,
    primary key (decision_id, evidence_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    check (btrim(weight_code) <> ''),
    check (btrim(reason) <> ''),
    check (weight_code in ('ACCEPTED','PARTIAL','EXCLUDED')),
    check (weight_code='ACCEPTED' or reason is not null)
);

-- 22 核賠與通知 · decision_deaths　核賠採用身故查證
create table decision_deaths (
    decision_id uuid not null,
    incident_party_id uuid not null,
    checked_at timestamptz not null,
    primary key (decision_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (incident_party_id, checked_at) references death_findings (incident_party_id, checked_at) on delete restrict
);

-- 22 核賠與通知 · decision_causes　核賠採用事故原因
create table decision_causes (
    decision_id uuid not null,
    incident_id uuid not null,
    cause_code text not null,
    finding_code text not null,
    primary key (decision_id, incident_id, cause_code),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (incident_id, cause_code) references incident_causes (incident_id, cause_code) on delete restrict,
    check (btrim(cause_code) <> ''),
    check (btrim(finding_code) <> '')
);

-- 22 核賠與通知 · decision_findings　核賠採用失能與長照認定
create table decision_findings (
    decision_id uuid not null,
    finding_id uuid not null,
    basis_role text not null,
    primary key (decision_id, finding_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (finding_id) references functional_findings (finding_id) on delete restrict,
    check (btrim(basis_role) <> ''),
    check (basis_role in ('CURRENT','PRIOR'))
);

-- 22 核賠與通知 · decision_survival　核賠採用生存查證
create table decision_survival (
    decision_id uuid not null,
    check_id uuid not null,
    primary key (decision_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (check_id) references survival_checks (check_id) on delete restrict
);

-- 22 核賠與通知 · decision_losses　核定損失
create table decision_losses (
    decision_id uuid not null,
    loss_id uuid not null,
    assessed_amount numeric(22,4) not null,
    liability_mode text,
    primary key (decision_id, loss_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (loss_id) references losses (loss_id) on delete restrict,
    check (assessed_amount <> 'NaN'::numeric),
    check (assessed_amount >= 0),
    check (btrim(liability_mode) <> ''),
    check (liability_mode in ('PROPORTIONAL','JOINT'))
);

-- 17 損失與責任 · loss_assessment_evidence　定損憑據
create table loss_assessment_evidence (
    decision_id uuid not null,
    loss_id uuid not null,
    evidence_id uuid not null,
    primary key (decision_id, loss_id, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (decision_id, loss_id) references decision_losses (decision_id, loss_id) on delete restrict
);

-- 17 損失與責任 · liability_shares　賠償責任分攤
create table liability_shares (
    decision_id uuid not null,
    loss_id uuid not null,
    party_id uuid not null,
    share_ratio numeric(16,6) not null,
    primary key (decision_id, loss_id, party_id),
    foreign key (party_id) references parties (party_id) on delete restrict,
    foreign key (decision_id, loss_id) references decision_losses (decision_id, loss_id) on delete restrict,
    check (share_ratio <> 'NaN'::numeric),
    check (share_ratio between 0 and 1)
);

-- 22 核賠與通知 · decision_seals　理賠決定封存
create table decision_seals (
    decision_id uuid not null,
    sealed_at timestamptz not null,
    primary key (decision_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict
);

-- 20 理算與前項給付 · calculation_prior_awards　理算引用的其他項目核定
create table calculation_prior_awards (
    run_id uuid not null,
    source_decision_id uuid not null,
    line_no integer,
    primary key (run_id,source_decision_id),
    unique (run_id,line_no),
    foreign key (run_id) references claim_calculations (run_id),
    foreign key (source_decision_id) references decision_seals (decision_id),
    foreign key (run_id,line_no) references calculation_items (run_id,line_no)
);

-- 22 核賠與通知 · decision_notices　理賠決定通知
create table decision_notices (
    decision_id uuid not null,
    recipient_id uuid not null,
    evidence_id uuid not null,
    primary key (decision_id, recipient_id, evidence_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (recipient_id) references parties (party_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 22 核賠與通知 · limit_movements　限額異動
create table limit_movements (
    decision_id uuid not null,
    account_ref text not null,
    delta_amount numeric(22,4) not null,
    primary key (decision_id, account_ref),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (account_ref) references limit_accounts (account_ref) on delete restrict,
    check (btrim(account_ref) <> ''),
    check (delta_amount <> 'NaN'::numeric)
);

-- 23 給付權利與義務 · beneficiary_findings　給付權利人認定
create table beneficiary_findings (
    decision_id uuid not null,
    beneficiary_id uuid not null,
    basis_code text not null,
    result_code text not null,
    right_amount numeric(22,4),
    primary key (decision_id, beneficiary_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (beneficiary_id) references parties (party_id) on delete restrict,
    check (btrim(basis_code) <> ''),
    check (btrim(result_code) <> ''),
    check (result_code in ('ELIGIBLE','WAIVED','INELIGIBLE')),
    check (right_amount <> 'NaN'::numeric),
    check (right_amount is null or (result_code='ELIGIBLE' and right_amount>0))
);

-- 23 給付權利與義務 · beneficiary_finding_evidence　給付權利認定憑據
create table beneficiary_finding_evidence (
    decision_id uuid not null,
    beneficiary_id uuid not null,
    evidence_id uuid not null,
    primary key (decision_id, beneficiary_id, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (decision_id, beneficiary_id) references beneficiary_findings (decision_id, beneficiary_id) on delete restrict
);

-- 23 給付權利與義務 · benefit_obligations　保險給付義務
create table benefit_obligations (
    obligation_id uuid not null,
    review_unit_id uuid not null,
    obligation_ref text not null check (btrim(obligation_ref)<>''),
    primary key (obligation_id),
    unique (review_unit_id,obligation_ref),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict
);

-- 23 給付權利與義務 · period_rights　各版給付權利
create table period_rights (
    decision_id uuid not null,
    beneficiary_id uuid not null,
    obligation_id uuid not null,
    foreign key (obligation_id) references benefit_obligations (obligation_id) on delete restrict,
    amount numeric(22,4) not null,
    primary key (decision_id,beneficiary_id,obligation_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (beneficiary_id) references parties (party_id) on delete restrict,
    check (amount>0 and amount<'NaN'::numeric),
    foreign key (decision_id,beneficiary_id) references beneficiary_findings (decision_id,beneficiary_id) on delete restrict
);

-- 23 給付權利與義務 · awarded_benefits　核定給付內容
create table awarded_benefits (
    benefit_id uuid not null,
    decision_id uuid not null,
    benefit_kind text not null,
    primary key (benefit_id),
    unique (decision_id, benefit_kind),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    check (btrim(benefit_kind) <> ''),
    check (benefit_kind in ('CASH','WAIVER'))
);

-- 23 給付權利與義務 · premium_waivers　保費豁免
create table premium_waivers (
    benefit_id uuid not null,
    premium_ref text not null,
    starts_on date not null,
    ends_before date,
    primary key (benefit_id, premium_ref, starts_on),
    foreign key (benefit_id) references awarded_benefits (benefit_id) on delete restrict,
    check (btrim(premium_ref) <> ''),
    check (ends_before > starts_on)
);

-- 23 給付權利與義務 · waiver_events　豁免狀態異動
create table waiver_events (
    benefit_id uuid not null,
    premium_ref text not null,
    starts_on date not null,
    effective_on date not null,
    state_code text not null,
    evidence_id uuid not null,
    primary key (benefit_id, premium_ref, starts_on, effective_on),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (benefit_id, premium_ref, starts_on) references premium_waivers (benefit_id, premium_ref, starts_on) on delete restrict,
    check (btrim(premium_ref) <> ''),
    check (btrim(state_code) <> ''),
    check (effective_on>=starts_on and state_code in ('APPLIED','SUSPENDED','RESUMED','REVOKED'))
);

-- 23 給付權利與義務 · fund_redemptions　基金贖回
create table fund_redemptions (
    trade_ref text not null,
    decision_id uuid not null,
    fund_ref text not null,
    valuation_on date not null,
    units numeric(16,6) not null,
    proceeds numeric(22,4) not null,
    primary key (trade_ref),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    check (btrim(trade_ref) <> ''),
    check (btrim(fund_ref) <> ''),
    check (units <> 'NaN'::numeric),
    check (proceeds <> 'NaN'::numeric),
    check (units > 0 and proceeds >= 0)
);

-- 24 分期與分配 · benefit_installments　保險給付期次
create table benefit_installments (
    installment_id uuid not null,
    benefit_id uuid not null,
    installment_no integer not null,
    due_on date not null,
    approved_amount numeric(22,4) not null,
    entitlement_on date not null,
    obligation_id uuid not null,
    foreign key (obligation_id) references benefit_obligations (obligation_id) on delete restrict,
    primary key (installment_id),
    unique (benefit_id, installment_no),
    foreign key (benefit_id) references awarded_benefits (benefit_id) on delete restrict,
    check (approved_amount <> 'NaN'::numeric),
    check (installment_no > 0 and approved_amount > 0)
);

-- 24 分期與分配 · installment_survival　期次生存查證
create table installment_survival (
    installment_id uuid not null,
    check_id uuid not null,
    primary key (installment_id, check_id),
    foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
    foreign key (check_id) references survival_checks (check_id) on delete restrict
);

-- 24 分期與分配 · installment_findings　期次失能與長照認定
create table installment_findings (
    installment_id uuid not null,
    finding_id uuid not null,
    primary key (installment_id, finding_id),
    foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
    foreign key (finding_id) references functional_findings (finding_id) on delete restrict
);

-- 24 分期與分配 · installment_events　期次付款管制
create table installment_events (
    installment_id uuid not null,
    event_no integer not null,
    state_code text not null,
    evidence_id uuid not null,
    primary key (installment_id, event_no),
    foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    check (btrim(state_code) <> ''),
    check (event_no>0 and state_code in ('HELD','RELEASED','CANCELLED'))
);

-- 24 分期與分配 · benefit_allocations　給付權利人分配明細
create table benefit_allocations (
    allocation_id uuid not null,
    installment_id uuid not null,
    beneficiary_id uuid not null,
    principal numeric(22,4) not null,
    primary key (allocation_id),
    unique (installment_id, beneficiary_id),
    foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
    foreign key (beneficiary_id) references parties (party_id) on delete restrict,
    check (principal <> 'NaN'::numeric),
    check (principal > 0)
);

-- 24 分期與分配 · settlement_adjustments　給付結算調整
create table settlement_adjustments (
    allocation_id uuid not null,
    adjustment_ref text not null,
    adjustment_code text not null,
    amount numeric(22,4) not null,
    primary key (allocation_id, adjustment_ref),
    foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
    check (btrim(adjustment_ref) <> ''),
    check (btrim(adjustment_code) <> ''),
    check (amount <> 'NaN'::numeric),
    check (amount <> 0),
    check (adjustment_code in ('REVISION','INTEREST','TAX','OFFSET'))
);

-- 25 遲延利息 · late_interest_calculations　遲延利息理算
create table late_interest_calculations (
    calculation_id uuid not null,
    deadline_id uuid not null,
    allocation_id uuid not null,
    foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
    until_on date not null,
    calculated_at timestamptz not null,
    evidence_id uuid not null,
    primary key (calculation_id),
    unique (allocation_id,calculated_at),
    foreign key (deadline_id) references claim_deadlines (deadline_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 25 遲延利息 · interest_suspensions　停計期間
create table interest_suspensions (
    calculation_id uuid not null,
    from_on date not null,
    until_on date not null,
    reason_code text not null check (btrim(reason_code) <> ''),
    evidence_id uuid not null,
    primary key (calculation_id,from_on),
    foreign key (calculation_id) references late_interest_calculations (calculation_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    check (until_on>from_on)
);

-- 25 遲延利息 · interest_segments　計息區段
create table interest_segments (
    calculation_id uuid not null,
    from_on date not null,
    until_on date not null,
    principal numeric(22,4) not null,
    annual_rate numeric(18,12) not null,
    amount numeric(22,4) not null,
    primary key (calculation_id,from_on),
    foreign key (calculation_id) references late_interest_calculations (calculation_id) on delete restrict,
    check (until_on>from_on and principal>0 and principal<'NaN'::numeric and annual_rate>=0 and annual_rate<'NaN'::numeric and amount>=0 and amount<'NaN'::numeric)
);

-- 26 付款與退匯 · settlement_authorizations　結算調整授權
create table settlement_authorizations (
    authorization_ref text not null,
    allocation_id uuid not null,
    adjustment_code text not null,
    amount numeric(22,4) not null,
    approver_ref text not null,
    evidence_id uuid not null,
    accrual_from date,
    accrual_until date,
    primary key (authorization_ref),
    foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    check (btrim(authorization_ref) <> ''),
    check (btrim(adjustment_code) <> ''),
    check (amount <> 'NaN'::numeric),
    check (btrim(approver_ref) <> ''),
    check (((adjustment_code='INTEREST' and amount<>0 and accrual_from is not null and accrual_until is not null and accrual_until>accrual_from) or (adjustment_code in ('TAX','OFFSET') and amount<0 and accrual_from is null and accrual_until is null)))
);

-- 25 遲延利息 · late_interest_decisions　遲延利息核定
create table late_interest_decisions (
    calculation_id uuid not null,
    decided_at timestamptz not null,
    reviewer_ref text not null check (btrim(reviewer_ref) <> ''),
    amount numeric(22,4) not null,
    reason text check (btrim(reason) <> ''),
    authorization_ref text check (btrim(authorization_ref) <> ''),
    primary key (calculation_id),
    foreign key (calculation_id) references late_interest_calculations (calculation_id) on delete restrict,
    foreign key (authorization_ref) references settlement_authorizations (authorization_ref) on delete restrict,
    unique (authorization_ref),
    check (amount>=0 and amount<'NaN'::numeric)
);

-- 26 付款與退匯 · payment_instructions　付款指示
create table payment_instructions (
    instruction_id uuid not null,
    idempotency_key text not null,
    payee_id uuid not null,
    currency_code text not null,
    requested_amount numeric(22,4) not null,
    primary key (instruction_id),
    unique (idempotency_key),
    foreign key (payee_id) references parties (party_id) on delete restrict,
    check (btrim(idempotency_key) <> ''),
    check (btrim(currency_code) <> ''),
    check (requested_amount <> 'NaN'::numeric),
    check (requested_amount > 0)
);

-- 26 付款與退匯 · fx_confirmations　匯率確認
create table fx_confirmations (
    instruction_id uuid not null,
    rate numeric(16,6) not null,
    rounding_scale integer not null,
    evidence_id uuid not null,
    primary key (instruction_id),
    foreign key (instruction_id) references payment_instructions (instruction_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    check (rate <> 'NaN'::numeric),
    check (rate>0 and rounding_scale between 0 and 4)
);

-- 26 付款與退匯 · instruction_lines　付款指示明細
create table instruction_lines (
    instruction_id uuid not null,
    allocation_id uuid not null,
    reserved_amount numeric(22,4) not null,
    interest_amount numeric(22,4) not null check (interest_amount between 0 and reserved_amount),
    primary key (instruction_id, allocation_id),
    foreign key (instruction_id) references payment_instructions (instruction_id) on delete restrict,
    foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
    check (reserved_amount <> 'NaN'::numeric),
    check (reserved_amount > 0)
);

-- 26 付款與退匯 · payment_events　付款狀態異動
create table payment_events (
    instruction_id uuid not null,
    event_no integer not null,
    state_code text not null,
    occurred_at timestamptz not null,
    actor_ref text not null,
    reason text,
    primary key (instruction_id, event_no),
    foreign key (instruction_id) references payment_instructions (instruction_id) on delete restrict,
    check (btrim(state_code) <> ''),
    check (btrim(actor_ref) <> ''),
    check (btrim(reason) <> ''),
    check (event_no > 0)
);

-- 26 付款與退匯 · payouts　實際付款
create table payouts (
    payment_ref text not null,
    instruction_id uuid not null,
    payee_id uuid not null,
    paid_on date not null,
    currency_code text not null,
    paid_amount numeric(22,4) not null,
    primary key (payment_ref),
    unique (instruction_id),
    foreign key (instruction_id) references payment_instructions (instruction_id) on delete restrict,
    foreign key (payee_id) references parties (party_id) on delete restrict,
    check (btrim(payment_ref) <> ''),
    check (btrim(currency_code) <> ''),
    check (paid_amount <> 'NaN'::numeric),
    check (paid_amount > 0)
);

-- 26 付款與退匯 · payout_lines　實付明細
create table payout_lines (
    payment_ref text not null,
    allocation_id uuid not null,
    settled_amount numeric(22,4) not null,
    primary key (payment_ref, allocation_id),
    foreign key (payment_ref) references payouts (payment_ref) on delete restrict,
    foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
    check (btrim(payment_ref) <> ''),
    check (settled_amount <> 'NaN'::numeric),
    check (settled_amount > 0)
);

-- 26 付款與退匯 · payout_reversals　付款沖正
create table payout_reversals (
    payment_ref text not null,
    reversal_ref text not null,
    reversed_on date not null,
    reason text not null,
    primary key (payment_ref),
    unique (reversal_ref),
    foreign key (payment_ref) references payouts (payment_ref) on delete restrict,
    check (btrim(payment_ref) <> ''),
    check (btrim(reversal_ref) <> ''),
    check (btrim(reason) <> '')
);

-- 26 付款與退匯 · interest_returns　溢付利息收回
create table interest_returns (
    receipt_ref text not null check (btrim(receipt_ref)<>''),
    allocation_id uuid not null,
    received_on date not null,
    amount numeric(22,4) not null check (amount>0 and amount<'NaN'::numeric),
    primary key (receipt_ref),
    foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict
);

-- 27 追收與抵銷 · claim_recoveries　理賠回收
create table claim_recoveries (
    recovery_id uuid not null,
    review_unit_id uuid not null,
    recovery_kind text not null,
    counterparty_id uuid not null,
    basis_ref text not null,
    expected_amount numeric(22,4) not null,
    primary key (recovery_id),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    foreign key (counterparty_id) references parties (party_id) on delete restrict,
    check (btrim(recovery_kind) <> ''),
    check (btrim(basis_ref) <> ''),
    check (expected_amount <> 'NaN'::numeric),
    check (expected_amount > 0)
);

-- 27 追收與抵銷 · decision_recoveries　改判追收
create table decision_recoveries (
    recovery_id uuid not null,
    decision_id uuid not null,
    primary key (recovery_id),
    foreign key (recovery_id) references claim_recoveries (recovery_id) on delete restrict,
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict
);

-- 27 追收與抵銷 · recovery_sources　追收來源
create table recovery_sources (
    recovery_id uuid not null,
    payment_ref text not null,
    allocation_id uuid not null,
    amount numeric(22,4) not null,
    primary key (recovery_id, payment_ref, allocation_id),
    foreign key (recovery_id) references claim_recoveries (recovery_id) on delete restrict,
    foreign key (payment_ref, allocation_id) references payout_lines (payment_ref, allocation_id) on delete restrict,
    check (btrim(payment_ref) <> ''),
    check (amount <> 'NaN'::numeric),
    check (amount > 0)
);

-- 27 追收與抵銷 · decision_offsets　改判沖減
create table decision_offsets (
    allocation_id uuid not null,
    adjustment_ref text not null,
    decision_id uuid not null,
    primary key (allocation_id, adjustment_ref),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (allocation_id, adjustment_ref) references settlement_adjustments (allocation_id, adjustment_ref) on delete restrict,
    check (btrim(adjustment_ref) <> '')
);

-- 27 追收與抵銷 · collection_authorities　代領授權
create table collection_authorities (
    instruction_id uuid not null,
    allocation_id uuid not null,
    evidence_id uuid not null,
    primary key (instruction_id, allocation_id, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (instruction_id, allocation_id) references instruction_lines (instruction_id, allocation_id) on delete restrict
);

-- 27 追收與抵銷 · recovery_releases　追收沖銷
create table recovery_releases (
    decision_id uuid not null,
    recovery_id uuid not null,
    payment_ref text not null check (btrim(payment_ref) <> ''),
    allocation_id uuid not null,
    amount numeric(22,4) not null,
    primary key (decision_id,recovery_id,payment_ref,allocation_id),
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict,
    foreign key (recovery_id) references claim_recoveries (recovery_id) on delete restrict,
    foreign key (allocation_id) references benefit_allocations (allocation_id) on delete restrict,
    check (amount>0 and amount<'NaN'::numeric),
    foreign key (recovery_id,payment_ref,allocation_id) references recovery_sources (recovery_id,payment_ref,allocation_id) on delete restrict
);

-- 27 追收與抵銷 · recovery_receipts　理賠回收款實收
create table recovery_receipts (
    receipt_key text not null,
    recovery_id uuid not null,
    received_on date not null,
    amount numeric(22,4) not null,
    primary key (receipt_key),
    foreign key (recovery_id) references claim_recoveries (recovery_id) on delete restrict,
    check (btrim(receipt_key) <> ''),
    check (amount <> 'NaN'::numeric),
    check (amount > 0)
);

-- 27 追收與抵銷 · recovery_applications　回收款分攤
create table recovery_applications (
    receipt_key text not null,
    payment_ref text not null,
    allocation_id uuid not null,
    amount numeric(22,4) not null check (amount>0 and amount<'NaN'::numeric),
    primary key (receipt_key,payment_ref,allocation_id),
    foreign key (receipt_key) references recovery_receipts (receipt_key) on delete restrict,
    foreign key (payment_ref,allocation_id) references payout_lines (payment_ref,allocation_id) on delete restrict
);

-- 28 會計與結案後複查 · journal_entries　會計分錄
create table journal_entries (
    journal_id uuid not null,
    source_ref text not null,
    posted_on date not null,
    primary key (journal_id),
    unique (source_ref),
    check (btrim(source_ref) <> '')
);

-- 28 會計與結案後複查 · journal_lines　分錄明細
create table journal_lines (
    journal_id uuid not null,
    line_no integer not null,
    account_code text not null,
    currency_code text not null,
    signed_amount numeric(22,4) not null,
    primary key (journal_id, line_no),
    foreign key (journal_id) references journal_entries (journal_id) on delete restrict,
    check (btrim(account_code) <> ''),
    check (btrim(currency_code) <> ''),
    check (signed_amount <> 'NaN'::numeric),
    check (line_no > 0 and signed_amount <> 0)
);

-- 28 會計與結案後複查 · review_cases　審查事項
create table review_cases (
    review_id uuid not null,
    review_unit_id uuid not null,
    review_kind text not null,
    opened_at timestamptz not null,
    primary key (review_id),
    foreign key (review_unit_id) references claim_review_units (review_unit_id) on delete restrict,
    check (btrim(review_kind) <> '')
);

-- 28 會計與結案後複查 · review_evidence　審查憑據
create table review_evidence (
    review_id uuid not null,
    evidence_id uuid not null,
    primary key (review_id, evidence_id),
    foreign key (review_id) references review_cases (review_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

-- 28 會計與結案後複查 · review_decisions　審查所涉原決定
create table review_decisions (
    review_id uuid not null,
    decision_id uuid not null,
    primary key (review_id),
    foreign key (review_id) references review_cases (review_id) on delete restrict,
    foreign key (decision_id) references claim_decisions (decision_id) on delete restrict
);

-- 28 會計與結案後複查 · review_outcomes　審查結論
create table review_outcomes (
    review_id uuid not null,
    closed_at timestamptz not null,
    result_code text not null,
    replacement_id uuid,
    primary key (review_id),
    foreign key (review_id) references review_cases (review_id) on delete restrict,
    foreign key (replacement_id) references claim_decisions (decision_id) on delete restrict,
    check (btrim(result_code) <> '')
);

create index ix_identity_reviews_party_id on identity_reviews (party_id);
create index ix_submission_items_submission_id on submission_items (submission_id);
create index ix_item_parties_party_id on item_parties (party_id);
create index ix_incident_parties_party_id on incident_parties (party_id);
create index ix_item_incidents_incident_id on item_incidents (incident_id);
create index ix_incident_links_subsequent_id on incident_links (subsequent_id);
create index ix_functional_findings_incident_party_id on functional_findings (incident_party_id);
create index ix_survival_checks_party_id on survival_checks (party_id);
create index ix_medical_encounters_incident_party_id on medical_encounters (incident_party_id);
create index ix_item_stays_encounter_id on item_stays (encounter_id);
create index ix_procedures_incident_party_id on procedures (incident_party_id);
create index ix_assessments_incident_party_id on assessments (incident_party_id);
create index ix_assessment_results_instrument_code on assessment_results (instrument_code, version_code, metric_code);
create index ix_medical_receipts_incident_party_id on medical_receipts (incident_party_id);
create index ix_receipt_line_encounters_encounter_id on receipt_line_encounters (encounter_id);
create index ix_item_receipt_lines_receipt_ref on item_receipt_lines (receipt_ref, line_no);
create index ix_policy_roles_party_id on policy_roles (party_id);
create index ix_policy_claims_policy_version_ref on policy_claims (policy_version_ref);
create index ix_item_review_units_review_unit_id on item_review_units (review_unit_id);
create index ix_benefit_due_events_party_id on benefit_due_events (party_id);
create index ix_member_eligibility_party_id on member_eligibility (party_id);
create index ix_claim_decisions_prior_decision_id on claim_decisions (prior_decision_id);
create index ix_claim_reserve_lines_category_code on claim_reserve_lines (category_code);
create index ix_reserve_movements_reserve_line_id on reserve_movements (reserve_line_id);
create index ix_decision_deaths_incident_party_id on decision_deaths (incident_party_id, checked_at);
create index ix_decision_causes_incident_id on decision_causes (incident_id, cause_code);
create index ix_decision_findings_finding_id on decision_findings (finding_id);
create index ix_decision_survival_check_id on decision_survival (check_id);
create index ix_fund_redemptions_decision_id on fund_redemptions (decision_id);
create index ix_beneficiary_findings_beneficiary_id on beneficiary_findings (beneficiary_id);
create index ix_installment_survival_check_id on installment_survival (check_id);
create index ix_installment_findings_finding_id on installment_findings (finding_id);
create index ix_benefit_allocations_beneficiary_id on benefit_allocations (beneficiary_id);
create index ix_payouts_payee_id on payouts (payee_id);
create index ix_payout_lines_allocation_id on payout_lines (allocation_id);
create index ix_losses_incident_party_id on losses (incident_party_id);
create index ix_losses_object_id on losses (object_id);
create index ix_item_losses_loss_id on item_losses (loss_id);
create index ix_decision_losses_loss_id on decision_losses (loss_id);
create index ix_liability_shares_party_id on liability_shares (party_id);
create index ix_coverage_subjects_subject_id on coverage_subjects (subject_id);
create index ix_evidence_records_type_code on evidence_records (type_code);
create index ix_evidence_records_issuer_party_id on evidence_records (issuer_party_id);
create index ix_identity_review_evidence_evidence_id on identity_review_evidence (evidence_id);
create index ix_item_evidence_evidence_id on item_evidence (evidence_id);
create index ix_death_finding_evidence_evidence_id on death_finding_evidence (evidence_id);
create index ix_functional_finding_evidence_evidence_id on functional_finding_evidence (evidence_id);
create index ix_survival_check_evidence_evidence_id on survival_check_evidence (evidence_id);
create index ix_diagnosis_evidence_evidence_id on diagnosis_evidence (evidence_id);
create index ix_member_eligibility_evidence_evidence_id on member_eligibility_evidence (evidence_id);
create index ix_beneficiary_finding_evidence_evidence_id on beneficiary_finding_evidence (evidence_id);
create index ix_loss_assessment_evidence_evidence_id on loss_assessment_evidence (evidence_id);
create index ix_decision_evidence_evidence_id on decision_evidence (evidence_id);
create index ix_review_unit_claimants_party_id on review_unit_claimants (party_id);
create index ix_review_unit_incidents_incident_id on review_unit_incidents (incident_id);
create index ix_claim_calculations_review_unit_id on claim_calculations (review_unit_id);
create index ix_claim_calculations_rule_version_id on claim_calculations (rule_version_id);
create index ix_claim_calculations_snapshot_id on claim_calculations (snapshot_id);
create index ix_run_incidents_revision_id on run_incidents (revision_id);
create index ix_run_evidence_evidence_id on run_evidence (evidence_id);
create index ix_limit_movements_account_ref on limit_movements (account_ref);
create index ix_payment_instructions_payee_id on payment_instructions (payee_id);
create index ix_instruction_lines_allocation_id on instruction_lines (allocation_id);
create index ix_claim_recoveries_review_unit_id on claim_recoveries (review_unit_id);
create index ix_claim_recoveries_counterparty_id on claim_recoveries (counterparty_id);
create index ix_recovery_receipts_recovery_id on recovery_receipts (recovery_id);
create index ix_decision_recoveries_decision_id on decision_recoveries (decision_id);
create index ix_decision_offsets_decision_id on decision_offsets (decision_id);
create index ix_review_unit_losses_loss_id on review_unit_losses (loss_id);
create index ix_review_cases_review_unit_id on review_cases (review_unit_id);
create index ix_review_outcomes_replacement_id on review_outcomes (replacement_id);
create index ix_organization_unit_relations_parent_unit_id on organization_unit_relations (parent_unit_id);
create index ix_party_roles_organization_id on party_roles (organization_id);
create index ix_party_assignments_unit_id on party_assignments (unit_id);
create index ix_group_coverage_units_unit_id on group_coverage_units (unit_id);
create index ix_group_enrollments_insured_id on group_enrollments (insured_id);
create index ix_group_enrollments_member_id on group_enrollments (member_id);
create index ix_enrollment_evidence_evidence_id on enrollment_evidence (evidence_id);
create index ix_run_group_basis_assignment_id on run_group_basis (assignment_id);
create index ix_run_group_basis_enrollment_id on run_group_basis (enrollment_id);
create index ix_claim_unit_assignments_unit_id on claim_unit_assignments (unit_id);
create index ix_coverage_relations_related_coverage_id on coverage_relations (related_coverage_id);
create index ix_coverage_benefits_benefit_code on coverage_benefits (benefit_code);
create index ix_benefit_term_applications_modifier_id on benefit_term_applications (modifier_id);
create index ix_benefit_subjects_coverage_id on benefit_subjects (coverage_id, subject_id);
create index ix_benefit_rules_rule_version_id on benefit_rules (rule_version_id);
create index ix_claim_targets_subject_id on claim_targets (subject_id);
create index ix_coverage_assessments_item_id on coverage_assessments (item_id);
create index ix_claim_identities_identity_entry_id on claim_identities (identity_entry_id, reviewed_at);
create index ix_revision_evidence_evidence_id on revision_evidence (evidence_id);
create index ix_review_decisions_decision_id on review_decisions (decision_id);
create index ix_run_expenses_receipt_ref on run_expenses (receipt_ref, line_no, encounter_id);
create index ix_run_limits_account_ref on run_limits (account_ref);
create index ix_recovery_sources_payment_ref on recovery_sources (payment_ref, allocation_id);
create index ix_collection_authorities_evidence_id on collection_authorities (evidence_id);
create index ix_benefit_occurrences_basis_id on benefit_occurrences (basis_id);
create index ix_benefit_occurrences_coverage_id on benefit_occurrences (coverage_id, benefit_ref, subject_id);
create index ix_claim_item_assignments_item_id on claim_item_assignments (item_id);
create index ix_claim_links_related_id on claim_links (related_id);
create index ix_run_basis_dates_evidence_id on run_basis_dates (evidence_id);
create index ix_run_terms_modifier_id on run_terms (modifier_id);
create index ix_rule_modifiers_modifier_id on rule_modifiers (modifier_id);
create index ix_input_evidence_run_id on input_evidence (run_id, evidence_id);
create index ix_run_identities_identity_entry_id on run_identities (identity_entry_id, reviewed_at);
create index ix_plan_benefits_coverage_id on plan_benefits (coverage_id, benefit_ref);
create index ix_review_evidence_evidence_id on review_evidence (evidence_id);
create index ix_decision_notices_recipient_id on decision_notices (recipient_id);
create index ix_decision_notices_evidence_id on decision_notices (evidence_id);
create index ix_installment_events_evidence_id on installment_events (evidence_id);
create index ix_waiver_events_evidence_id on waiver_events (evidence_id);
create index ix_settlement_authorizations_allocation_id on settlement_authorizations (allocation_id);
create index ix_settlement_authorizations_evidence_id on settlement_authorizations (evidence_id);
create index ix_fx_confirmations_evidence_id on fx_confirmations (evidence_id);
create index ix_limit_scopes_party_id on limit_scopes (party_id);
create index ix_limit_scopes_incident_id on limit_scopes (incident_id);
create index ix_limit_scopes_subject_id on limit_scopes (subject_id);
create index ix_limit_accounts_scope_ref on limit_accounts (scope_ref);
create index ix_coverage_limits_program_ref on coverage_limits (program_ref);
create index ix_review_unit_scopes_program_ref on review_unit_scopes (program_ref);
create index ix_review_unit_scopes_scope_ref on review_unit_scopes (scope_ref);
create index ix_review_unit_scopes_evidence_id on review_unit_scopes (evidence_id);
create index ix_identifier_lookup on party_identifiers (identifier_scheme, identifier_value);

-- 標的及其子型可在同一交易內依序建立，提交時驗證最終狀態。
create function check_subject_subtype() returns trigger
language plpgsql as $$
declare
    k uuid;
    kind text;
    actual text;
    n integer;
begin
    if tg_op = 'UPDATE' then
        if new.subject_id <> old.subject_id then
            raise exception 'Subject key is immutable';
        end if;
    end if;
    if tg_op = 'DELETE' then
        k := old.subject_id;
    else
        k := new.subject_id;
    end if;
    select subject_type into kind from insured_subjects where subject_id = k for update;
    if not found then
        return null;
    end if;
    select count(*), min(x.kind) into n, actual
    from (
        select 'PARTY'::text as kind from subject_parties where subject_id = k
        union all select 'PROPERTY' from subject_properties where subject_id = k
        union all select 'LIABILITY' from subject_liabilities where subject_id = k
        union all select 'INTEREST' from subject_interests where subject_id = k
        union all select 'GROUP' from subject_groups where subject_id = k
    ) x;
    if n <> 1 or actual is distinct from kind then
        raise exception 'Subject % requires exactly one subtype matching %', k, kind;
    end if;
    return null;
end;
$$;

create constraint trigger ck_insured_subjects_kind
after insert or update or delete on insured_subjects
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_parties_kind
after insert or update or delete on subject_parties
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_properties_kind
after insert or update or delete on subject_properties
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_liabilities_kind
after insert or update or delete on subject_liabilities
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_interests_kind
after insert or update or delete on subject_interests
deferrable initially deferred
for each row execute function check_subject_subtype();

create constraint trigger ck_subject_groups_kind
after insert or update or delete on subject_groups
deferrable initially deferred
for each row execute function check_subject_subtype();

-- 已建立的案件與保障固定所屬版本，改版須另建。
create function prevent_version_move() returns trigger
language plpgsql as $$
begin
    if new.policy_version_ref is distinct from old.policy_version_ref or
       (to_jsonb(new)->>'currency_code') is distinct from (to_jsonb(old)->>'currency_code') then
        raise exception 'Policy version cannot be reassigned';
    end if;
    return new;
end;
$$;

create trigger fix_claim_version before update on policy_claims
for each row execute function prevent_version_move();

create trigger fix_coverage_version before update on policy_coverages
for each row execute function prevent_version_move();

create function check_review_unit_version() returns trigger
language plpgsql as $$
begin
    if not exists (
        select 1 from policy_claims c
        join policy_coverages g on g.policy_version_ref = c.policy_version_ref
        where c.claim_id = new.claim_id and g.coverage_id = new.coverage_id
          and exists(select 1 from claim_targets ct where ct.claim_id=c.claim_id and ct.subject_id=new.subject_id)
        for key share of c, g
    ) then
        raise exception 'Coverage and claim must use the same policy version';
    end if;
    return new;
end;
$$;

create trigger ck_review_unit_version before insert or update on claim_review_units
for each row execute function check_review_unit_version();

-- 組織與自然人沿用相同的主體鍵，型別建立後不可互換。
create function validate_party_subtype() returns trigger
language plpgsql as $$
begin
    if tg_table_name = 'parties' then
        if new.party_kind is distinct from old.party_kind then
            raise exception 'Party kind is immutable';
        end if;
    else
        if not exists (select 1 from parties p where p.party_id = new.party_id
                       and p.party_kind = tg_argv[0]) then
            raise exception 'Incompatible party kind for %', tg_table_name;
        end if;
    end if;
    return new;
end;
$$;

create trigger fix_party_kind before update of party_kind on parties
for each row execute function validate_party_subtype();
create trigger require_org before insert on organizations
for each row execute function validate_party_subtype('ORG');
create trigger require_person before insert or update of party_id on persons
for each row execute function validate_party_subtype('PERSON');

-- 同一組織才能建立內部直接上下級，跨法人關係另依契約角色處理。
create function validate_unit_parent() returns trigger
language plpgsql as $$
begin
    if new.parent_unit_id is not null and not exists (
        select 1 from organization_units c join organization_units p
          on p.organization_id = c.organization_id
        where c.unit_id = new.child_unit_id and p.unit_id = new.parent_unit_id
    ) then
        raise exception 'Parent and child must belong to the same organization';
    end if;
    return new;
end;
$$;

create trigger check_unit_parent before insert on organization_unit_relations
for each row execute function validate_unit_parent();

-- 按事件日和資料截止時間回查，先選各期間當時最新的記載，再判定是否有效。
create function run_day(rid uuid, purpose_code text) returns date language sql stable as $$
    select coalesce((select x.basis_on from run_basis_dates x
                    where x.run_id=rid and x.purpose=purpose_code),r.basis_on)
    from claim_calculations r where r.run_id=rid
$$;

create function insured_person(eid uuid) returns uuid language sql stable as $$
    select coalesce(p.party_id,m.party_id) from claim_review_units e left join subject_parties p using(subject_id)
    left join member_eligibility m using(review_unit_id) where e.review_unit_id=eid
$$;

create function freeze_basis() returns trigger language plpgsql as $$
begin
    if tg_table_name='run_basis_dates' then
        if new.purpose='GROUP' and exists(select 1 from run_group_basis where run_id=new.run_id) then
            raise exception 'Set group day before enrollment selection';
        end if;
    elsif exists(select 1 from claim_calculations r where r.review_unit_id=new.review_unit_id) or exists(select 1 from review_unit_scopes where review_unit_id=new.review_unit_id) then
        raise exception 'Use a new responsibility for changed facts';
    end if;
    return new;
end;
$$;

create unique index uq_basis_single on run_basis_dates (run_id, purpose) where purpose in ('GROUP','COVERAGE','ASSESSMENT');

create function check_group_basis() returns trigger
language plpgsql as $$
begin
    if not exists (
        select 1
        from claim_calculations r
        join claim_review_units x on x.review_unit_id = r.review_unit_id
        join group_enrollments e on e.enrollment_id = new.enrollment_id
                               and e.coverage_id = x.coverage_id
        join party_assignments a on a.assignment_id = new.assignment_id
                                 and a.party_id = e.member_id
        join group_coverage_units u on u.coverage_id = e.coverage_id and u.unit_id = a.unit_id
        join insured_subjects s on s.subject_id = x.subject_id
        left join subject_parties sp on sp.subject_id = s.subject_id
        left join member_eligibility me on me.review_unit_id = x.review_unit_id
        where r.run_id = new.run_id
          and ((s.subject_type = 'PARTY' and sp.party_id = e.insured_id)
            or (s.subject_type = 'GROUP' and me.party_id = e.insured_id
                and (me.covered_from is null or me.covered_from <= run_day(r.run_id,'GROUP'))
                and (me.covered_until is null or run_day(r.run_id,'GROUP') < me.covered_until)))
          and a.recorded_at <= r.knowledge_at and e.recorded_at <= r.knowledge_at
          and a.valid_from <= run_day(r.run_id,'GROUP') and (a.valid_until is null or run_day(r.run_id,'GROUP') < a.valid_until)
          and e.valid_from <= run_day(r.run_id,'GROUP') and (e.valid_until is null or run_day(r.run_id,'GROUP') < e.valid_until)
          and not exists (
            select 1 from party_assignments b
            where b.party_id = a.party_id and b.unit_id = a.unit_id
              and b.assignment_code = a.assignment_code and b.valid_from = a.valid_from
              and b.recorded_at > a.recorded_at and b.recorded_at <= r.knowledge_at
          )
          and not exists (
            select 1 from group_enrollments c
            where c.coverage_id = e.coverage_id and c.insured_id = e.insured_id
              and c.member_id = e.member_id and c.valid_from = e.valid_from
              and c.recorded_at > e.recorded_at and c.recorded_at <= r.knowledge_at
          )
    ) then
        raise exception 'Invalid enrollment, insured, assignment or unit plan at calculation cutoff';
    end if;
    return new;
end;
$$;

create trigger validate_group_basis before insert on run_group_basis
for each row execute function check_group_basis();

-- 一套列寫入規則。呼叫端須同時帶入原版次作為更新條件。
create function enforce_row_write_mode() returns trigger
language plpgsql as $$
begin
    if tg_argv[0] = 'VERSIONED' then
        if tg_op = 'INSERT' then
            if new.lock_version is distinct from 1::bigint then
                raise exception 'Initial lock_version must be 1 on %', tg_table_name;
            end if;
            return new;
        elsif tg_op = 'UPDATE' then
            if new.lock_version is distinct from old.lock_version + 1 then
                raise exception 'Expected next lock_version on %', tg_table_name;
            end if;
            return new;
        end if;
    end if;
    raise exception '% is not allowed on %', tg_op, tg_table_name;
end;
$$;

create trigger write_parties before insert or update or delete on parties
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_persons before insert or update or delete on persons
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_party_identifiers before update on party_identifiers
for each row execute function enforce_row_write_mode('LINK');

create trigger write_evidence_sources before insert or update or delete on evidence_sources
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_evidence_types before insert or update or delete on evidence_types
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_evidence_records before update or delete on evidence_records
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_identity_evidence before update or delete on identity_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_identity_reviews before update or delete on identity_reviews
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_submissions before insert or update or delete on claim_submissions
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_submission_items before insert or update or delete on submission_items
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_item_parties before update on item_parties
for each row execute function enforce_row_write_mode('LINK');

create trigger write_incidents before insert or update or delete on incidents
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_incident_parties before insert or update or delete on incident_parties
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_incident_roles before update on incident_roles
for each row execute function enforce_row_write_mode('LINK');

create trigger write_incident_categories before update on incident_categories
for each row execute function enforce_row_write_mode('LINK');

create trigger write_incident_causes before update on incident_causes
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_incidents before update on item_incidents
for each row execute function enforce_row_write_mode('LINK');

create trigger write_death_findings before update or delete on death_findings
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_incident_links before update on incident_links
for each row execute function enforce_row_write_mode('LINK');

create trigger write_functional_findings before update or delete on functional_findings
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_survival_checks before update or delete on survival_checks
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_medical_encounters before insert or update or delete on medical_encounters
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_ward_segments before insert or update or delete on ward_segments
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_item_stays before update on item_stays
for each row execute function enforce_row_write_mode('LINK');

create trigger write_diagnoses before update or delete on diagnoses
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_procedures before insert or update or delete on procedures
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_assessments before insert or update or delete on assessments
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_assessment_metrics before update or delete on assessment_metrics
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_assessment_results before insert or update or delete on assessment_results
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_medical_receipts before insert or update or delete on medical_receipts
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_receipt_lines before insert or update or delete on receipt_lines
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_receipt_line_encounters before update on receipt_line_encounters
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_receipt_lines before update on item_receipt_lines
for each row execute function enforce_row_write_mode('LINK');

create trigger write_policy_versions before update or delete on policy_versions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_risk_objects before insert or update or delete on risk_objects
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_insured_subjects before update or delete on insured_subjects
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_subject_parties before update or delete on subject_parties
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_subject_properties before update or delete on subject_properties
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_subject_liabilities before update or delete on subject_liabilities
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_subject_interests before update or delete on subject_interests
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_subject_groups before update or delete on subject_groups
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_policy_coverages before update or delete on policy_coverages
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_coverage_subjects before update or delete on coverage_subjects
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_coverage_relations before update or delete on coverage_relations
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_coverage_effectivity before update or delete on coverage_effectivity
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_benefit_types before update or delete on benefit_types
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_coverage_benefits before update or delete on coverage_benefits
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_benefit_term_applications before update or delete on benefit_term_applications
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_benefit_subjects before update or delete on benefit_subjects
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_policy_roles before update or delete on policy_roles
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_policy_claims before insert or update or delete on policy_claims
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_claim_review_units before insert or update or delete on claim_review_units
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_item_review_units before update on item_review_units
for each row execute function enforce_row_write_mode('LINK');

create trigger write_benefit_due_events before insert or update or delete on benefit_due_events
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_member_eligibility before insert or update or delete on member_eligibility
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_review_unit_claimants before update on review_unit_claimants
for each row execute function enforce_row_write_mode('LINK');

create trigger write_review_unit_incidents before update on review_unit_incidents
for each row execute function enforce_row_write_mode('LINK');

create trigger write_incident_revisions before update or delete on incident_revisions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_calculation_rule_versions before update or delete on calculation_rule_versions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_calculations before update or delete on claim_calculations
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_run_incidents before update or delete on run_incidents
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_run_evidence before update or delete on run_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_calculation_inputs before update or delete on calculation_inputs
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_calculation_items before update or delete on calculation_items
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_calculation_adjustments before update or delete on calculation_adjustments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_decisions before update or delete on claim_decisions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_reserve_categories before update or delete on reserve_categories
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_reserve_lines before update or delete on claim_reserve_lines
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_reserve_movements before update or delete on reserve_movements
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_deaths before update or delete on decision_deaths
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_causes before update or delete on decision_causes
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_findings before update or delete on decision_findings
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_survival before update or delete on decision_survival
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_awarded_benefits before update or delete on awarded_benefits
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_premium_waivers before update or delete on premium_waivers
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_fund_redemptions before update or delete on fund_redemptions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_beneficiary_findings before update or delete on beneficiary_findings
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_benefit_installments before update or delete on benefit_installments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_installment_survival before update or delete on installment_survival
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_installment_findings before update or delete on installment_findings
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_benefit_allocations before update or delete on benefit_allocations
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_settlement_adjustments before update or delete on settlement_adjustments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_payment_instructions before update or delete on payment_instructions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_instruction_lines before update or delete on instruction_lines
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_events before update or delete on claim_events
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_review_unit_events before update or delete on review_unit_events
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_payment_events before update or delete on payment_events
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_payouts before update or delete on payouts
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_payout_lines before update or delete on payout_lines
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_losses before insert or update or delete on losses
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_item_losses before update on item_losses
for each row execute function enforce_row_write_mode('LINK');

create trigger write_decision_losses before update or delete on decision_losses
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_liability_shares before update or delete on liability_shares
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_identity_review_evidence before update or delete on identity_review_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_item_evidence before update on item_evidence
for each row execute function enforce_row_write_mode('LINK');

create trigger write_death_finding_evidence before update or delete on death_finding_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_functional_finding_evidence before update or delete on functional_finding_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_survival_check_evidence before update or delete on survival_check_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_diagnosis_evidence before update or delete on diagnosis_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_member_eligibility_evidence before update or delete on member_eligibility_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_beneficiary_finding_evidence before update or delete on beneficiary_finding_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_loss_assessment_evidence before update or delete on loss_assessment_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_evidence before update or delete on decision_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_payout_reversals before update or delete on payout_reversals
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_reserve_reversals before update or delete on reserve_reversals
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_recoveries before update or delete on claim_recoveries
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_recovery_receipts before update or delete on recovery_receipts
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_review_unit_losses before update on review_unit_losses
for each row execute function enforce_row_write_mode('LINK');

create trigger write_review_cases before update or delete on review_cases
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_review_outcomes before update or delete on review_outcomes
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_journal_entries before update or delete on journal_entries
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_journal_lines before update or delete on journal_lines
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_organizations before update or delete on organizations
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_organization_units before update or delete on organization_units
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_unit_names before update or delete on unit_names
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_organization_unit_relations before update or delete on organization_unit_relations
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_party_roles before update or delete on party_roles
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_party_assignments before update or delete on party_assignments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_group_coverage_units before update or delete on group_coverage_units
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_group_enrollments before update or delete on group_enrollments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_enrollment_evidence before update or delete on enrollment_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_run_group_basis before update or delete on run_group_basis
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_unit_assignments before update or delete on claim_unit_assignments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_limit_accounts before update or delete on limit_accounts
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_coverage_limits before update or delete on coverage_limits
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_limit_movements before update or delete on limit_movements
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_benefit_eligibility_periods before update or delete on benefit_eligibility_periods
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_recoveries before update or delete on decision_recoveries
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_offsets before update or delete on decision_offsets
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_benefit_rules before update or delete on benefit_rules
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_targets before update or delete on claim_targets
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_coverage_assessments before update or delete on coverage_assessments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_identities before update or delete on claim_identities
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_revision_causes before update or delete on revision_causes
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_revision_evidence before update or delete on revision_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_group_exclusions before update or delete on group_exclusions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_review_decisions before update or delete on review_decisions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_run_reviews before update or delete on run_reviews
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_seals before update or delete on decision_seals
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_expense_splits before update or delete on expense_splits
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_run_expenses before update or delete on run_expenses
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_run_limits before update or delete on run_limits
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_recovery_sources before update or delete on recovery_sources
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_collection_authorities before update or delete on collection_authorities
for each row execute function enforce_row_write_mode('APPEND');

-- 已領用的理算版本不可重新解釋。
create function validate_claim_chain() returns trigger
language plpgsql as $$
begin
    if tg_table_name = 'claim_calculations' then
        if not exists (select 1 from calculation_rule_versions r
          where r.rule_version_id = new.rule_version_id
            and r.recorded_at <= new.knowledge_at
            and r.valid_from <= new.basis_on
            and (r.valid_until is null or r.valid_until > new.basis_on)) then
            raise exception 'Rule unavailable at the selected dates';
        end if;
    elsif tg_table_name = 'run_incidents' then
        if not exists (
            select 1 from claim_calculations r
            join review_unit_incidents e on e.review_unit_id = r.review_unit_id
            join incident_revisions v on v.incident_id = e.incident_id
            join revision_evidence src on src.revision_id=v.revision_id
            join evidence_records s on s.evidence_id=src.evidence_id
            where r.run_id = new.run_id and v.revision_id = new.revision_id
              and s.received_at <= v.recorded_at and v.recorded_at <= r.knowledge_at
              and not exists (select 1 from incident_revisions later
                  where later.incident_id = v.incident_id and later.recorded_at > v.recorded_at
                    and later.recorded_at <= r.knowledge_at)
        ) then
            raise exception 'Incident version outside claim review unit or knowledge time';
        end if;
    elsif tg_table_name = 'run_evidence' then
        if not exists (select 1 from claim_calculations r join evidence_records e
             on e.received_at <= r.knowledge_at
             where r.run_id = new.run_id and e.evidence_id = new.evidence_id) then
            raise exception 'Evidence unavailable at calculation cutoff';
        end if;
    elsif tg_table_name = 'claim_decisions' then
        if not exists (select 1 from claim_calculations r where r.run_id = new.run_id
                        and r.calculated_at <= new.decided_at) then
            raise exception 'Decision predates its run';
        end if;
    elsif tg_table_name = 'awarded_benefits' then
        if not exists (select 1 from claim_decisions d where d.decision_id = new.decision_id
                         and d.decision_code in ('APPROVED','PARTIAL')) then
            raise exception 'No benefit allowed for this decision';
        end if;
    elsif tg_table_name in ('premium_waivers','benefit_installments') then
        if not exists (select 1 from awarded_benefits b where b.benefit_id = new.benefit_id
           and b.benefit_kind = case when tg_table_name = 'premium_waivers' then 'WAIVER' else 'CASH' end) then
            raise exception 'Incompatible benefit kind';
        end if;
    elsif tg_table_name = 'benefit_allocations' then
        if not exists (select 1 from benefit_installments i join awarded_benefits b using (benefit_id)
             join beneficiary_findings f on f.decision_id = b.decision_id
             where i.installment_id = new.installment_id and f.beneficiary_id = new.beneficiary_id
               and f.result_code = 'ELIGIBLE') then
            raise exception 'Beneficiary not eligible for this decision';
        end if;
    elsif tg_table_name = 'reserve_reversals' then
        if not exists (select 1 from reserve_movements a
            join reserve_movements b on a.reserve_line_id = b.reserve_line_id
            where a.posting_ref = new.original_ref and b.posting_ref = new.reversing_ref
              and a.delta_amount = -b.delta_amount and a.posted_on <= b.posted_on) then
            raise exception 'Invalid reserve reversal';
        end if;
    elsif tg_table_name = 'payout_lines' then
        if not exists (select 1 from payouts p join instruction_lines l using (instruction_id)
          where p.payment_ref = new.payment_ref and l.allocation_id = new.allocation_id
            and l.reserved_amount = new.settled_amount) then
            raise exception 'Payment does not match instruction allocation';
        end if;
    elsif tg_table_name = 'payout_reversals' then
        if not exists (select 1 from payouts p where p.payment_ref = new.payment_ref
                         and p.paid_on <= new.reversed_on) then
            raise exception 'Invalid payment reversal date';
        end if;
    end if;
    return new;
end;
$$;

create trigger validate_claim_calculations before insert on claim_calculations
for each row execute function validate_claim_chain();

create trigger validate_run_incidents before insert on run_incidents
for each row execute function validate_claim_chain();

create trigger validate_run_evidence before insert on run_evidence
for each row execute function validate_claim_chain();

create trigger validate_claim_decisions before insert on claim_decisions
for each row execute function validate_claim_chain();

create trigger validate_awarded_benefits before insert on awarded_benefits
for each row execute function validate_claim_chain();

create trigger validate_premium_waivers before insert on premium_waivers
for each row execute function validate_claim_chain();

create trigger validate_benefit_installments before insert on benefit_installments
for each row execute function validate_claim_chain();

create trigger validate_benefit_allocations before insert on benefit_allocations
for each row execute function validate_claim_chain();

create trigger validate_reserve_reversals before insert on reserve_reversals
for each row execute function validate_claim_chain();

create trigger validate_payout_lines before insert on payout_lines
for each row execute function validate_claim_chain();

create trigger validate_payout_reversals before insert on payout_reversals
for each row execute function validate_claim_chain();

create view v_calculation_totals as
select r.run_id, x.line_total, coalesce(y.manual_total,0) as manual_total,
       case when x.line_total is not null or y.manual_total is not null
            then coalesce(x.line_total,0) + coalesce(y.manual_total,0) end as suggested_amount
from claim_calculations r
left join (select run_id, sum(amount) as line_total from calculation_items group by run_id) x using (run_id)
left join (select run_id, sum(delta_amount) as manual_total from calculation_adjustments group by run_id) y using (run_id);

create view v_incident_history as
select revision_id, incident_id, effective_on, recorded_at,
       lead(recorded_at) over (partition by incident_id order by recorded_at) as known_until
from incident_revisions;

create view v_payment_parts as
select l.payment_ref,l.allocation_id,p.paid_on,l.settled_amount-i.interest_amount as principal_paid,
       i.interest_amount as interest_paid,r.reversed_on
from payout_lines l join payouts p using(payment_ref)
join instruction_lines i on i.instruction_id=p.instruction_id and i.allocation_id=l.allocation_id
left join payout_reversals r using(payment_ref);

create view v_allocation_posted as
with parts as (
 select a.allocation_id,
 a.principal+coalesce(sum(j.amount) filter(where j.adjustment_code<>'INTEREST'),0) as principal_due,
 coalesce(sum(j.amount) filter(where j.adjustment_code='INTEREST'),0) as interest_due
 from benefit_allocations a left join settlement_adjustments j using(allocation_id) group by a.allocation_id,a.principal
), remaining as (
 select x.*,coalesce(y.principal_paid,0) as principal_paid,
 coalesce(y.interest_paid,0)-coalesce(t.returned,0) as net_interest_paid
 from parts x left join (select allocation_id,sum(principal_paid) principal_paid,sum(interest_paid) interest_paid
 from v_payment_parts where reversed_on is null group by allocation_id) y using(allocation_id)
 left join (select allocation_id,sum(amount) returned from interest_returns group by allocation_id) t using(allocation_id)
)
select *,principal_due+interest_due payable,principal_paid+net_interest_paid paid,
 principal_due-principal_paid as principal_open,greatest(interest_due-net_interest_paid,0) interest_open,
 greatest(net_interest_paid-interest_due,0) interest_receivable,
 principal_due-principal_paid+greatest(interest_due-net_interest_paid,0) outstanding from remaining;

create function require_balanced_journal() returns trigger
language plpgsql as $$
begin
    if not exists (select 1 from journal_lines where journal_id = new.journal_id)
       or exists (select 1 from journal_lines where journal_id = new.journal_id
                  group by currency_code having sum(signed_amount) <> 0) then
        raise exception 'Unbalanced journal %', new.journal_id;
    end if;
    return null;
end;
$$;

create constraint trigger balance_header after insert on journal_entries
deferrable initially deferred for each row execute function require_balanced_journal();

create constraint trigger balance_lines after insert on journal_lines
deferrable initially deferred for each row execute function require_balanced_journal();

-- 涉及跨列判斷的交易一律使用 SERIALIZABLE，40001 由呼叫端整筆重試。
create function require_serializable() returns trigger language plpgsql as $$
begin
    if current_setting('transaction_isolation') <> 'serializable' then
        raise exception 'Serializable transaction required for %', tg_table_name;
    end if;
    if tg_op = 'DELETE' then return old; end if;
    return new;
end;
$$;

create unique index uq_decision_successor on claim_decisions(prior_decision_id)
where prior_decision_id is not null;

create function guard_run() returns trigger language plpgsql as $$
declare
    target uuid;
    prior uuid;
    prior_time timestamptz;
    scope_code text;
begin
    if tg_table_name = 'claim_review_units' then
        if exists (select 1 from claim_calculations where review_unit_id = old.review_unit_id)
           and (to_jsonb(new) - 'lock_version') is distinct from (to_jsonb(old) - 'lock_version') then
            raise exception 'Claim review unit already used';
        end if;
        return new;
    elsif tg_table_name in ('review_unit_claimants','review_unit_incidents') then
        target := case when tg_op = 'DELETE' then old.review_unit_id else new.review_unit_id end;
        if exists (select 1 from claim_calculations where review_unit_id = target) then
            raise exception 'Claim review unit associations frozen';
        end if;
        if tg_op = 'DELETE' then return old; end if;
        return new;
    end if;
    if tg_table_name <> 'claim_decisions' then
        if tg_table_name='run_reviews' then
            if new.step_no<>(select coalesce(max(step_no),0)+1 from run_reviews where run_id=new.run_id)
              or exists(select 1 from run_reviews where run_id=new.run_id and reviewed_at>new.reviewed_at) then
                raise exception 'Invalid review sequence';
            end if;
        elsif exists(select 1 from run_reviews where run_id=new.run_id and result_code='AUTHORIZED') then
            raise exception 'Calculation already authorized';
        end if;
        if exists (select 1 from claim_decisions where run_id = new.run_id) then
            raise exception 'Run already decided';
        end if;
        return new;
    end if;
    select e.review_unit_id, c.coverage_scope into strict target,scope_code
    from claim_calculations r join claim_review_units e using(review_unit_id)
    join policy_coverages c using(coverage_id) where r.run_id = new.run_id;
    if (select count(*) from (select run_id from run_group_basis union all select run_id from group_exclusions) g
        where g.run_id=new.run_id) <> (case when scope_code='GROUP' then 1 else 0 end) then
        raise exception 'Coverage and group basis disagree';
    end if;
    select d.decision_id,d.decided_at into prior,prior_time
    from claim_decisions d join claim_calculations r using(run_id)
    where r.review_unit_id = target order by d.decided_at desc limit 1;
    if prior is not null and not exists(select 1 from decision_seals where decision_id=prior) then
        raise exception 'Unsealed prior determination';
    end if;
    if new.prior_decision_id is distinct from prior or new.decided_at <= prior_time
       or new.prior_decision_id = new.decision_id then
        raise exception 'Invalid predecessor or decision time';
    end if;
    return new;
end;
$$;

create view v_assessments as
select a.*,c.review_unit_id,c.criterion_ref,c.assessment_ref
from benefit_eligibility_assessments a join assessment_cases c using(assessment_case_id);

create unique index uq_withdrawn_assessment on assessment_relations(previous_id)
where relation_type in ('CORRECTION','REVOCATION');
create index ix_assessment_history on benefit_eligibility_assessments(assessment_case_id,effective_on,assessed_at);

create view v_required_accounts as
select distinct r.run_id,s.program_ref,a.account_ref
from claim_calculations r join claim_review_units e using(review_unit_id)
join coverage_limits c on c.coverage_id=e.coverage_id and c.benefit_ref=e.benefit_ref
join review_unit_scopes s on s.review_unit_id=e.review_unit_id and s.program_ref=c.program_ref
join limit_bases b on b.run_id=r.run_id and b.program_ref=c.program_ref
join limit_accounts a on a.program_ref=s.program_ref and a.scope_ref=s.scope_ref
    and b.basis_on>=a.valid_from and b.basis_on<a.valid_until;

create view v_required_movements as
select decision_id,account_ref,sum(qty) as required_delta from (
    select d.decision_id,j.account_ref,j.target_usage as qty from claim_decisions d join run_limits j using(run_id)
    union all
    select d.decision_id,j.account_ref,-j.target_usage from claim_decisions d
    join claim_decisions p on p.decision_id=d.prior_decision_id join run_limits j on j.run_id=p.run_id
) u group by decision_id,account_ref;

create function check_limits() returns trigger language plpgsql as $$
declare
    target uuid;
    selected_run uuid;
    curr text;
    award numeric;
begin
    select r.review_unit_id,r.run_id,c.currency_code,coalesce(d.cash_entitlement,0)
    into strict target,selected_run,curr,award
    from claim_decisions d join claim_calculations r using(run_id)
    join claim_review_units e using(review_unit_id) join policy_claims c using(claim_id)
    where d.decision_id=new.decision_id;
    if tg_table_name='decision_recoveries' then
        if not exists(select 1 from claim_recoveries x join claim_decisions d on d.decision_id=new.decision_id
            where x.recovery_id=new.recovery_id and x.review_unit_id=target and x.recovery_kind='OVERPAYMENT'
            and d.prior_decision_id is not null) then raise exception 'Wrong recovery basis'; end if;
        return null;
    end if;
    if exists(select 1 from claim_review_units e join coverage_limits z using(coverage_id,benefit_ref)
       join limit_programs p using(program_ref)
       where e.review_unit_id=target and (
         (p.unit_code='AMOUNT' and p.currency_code<>curr)
         or not exists(select 1 from v_required_accounts v where v.run_id=selected_run and v.program_ref=p.program_ref)
         or exists(select 1 from limit_bases b where b.run_id=selected_run and b.program_ref=p.program_ref
            and not exists(select 1 from v_required_accounts v join limit_accounts a using(account_ref)
               where v.run_id=selected_run and v.program_ref=p.program_ref
                 and b.basis_on>=a.valid_from and b.basis_on<a.valid_until))
         or (p.mode_code='NET' and (select sum(j.target_usage) from run_limits j join limit_accounts a using(account_ref)
            where j.run_id=selected_run and a.program_ref=p.program_ref) is distinct from award)
       )) then raise exception 'Missing scope, period or unreconciled amount'; end if;
    if exists(select 1 from limit_bases h join evidence_records f using(evidence_id)
       join claim_calculations r using(run_id) join claim_review_units e using(review_unit_id)
       where h.run_id=selected_run and (f.received_at>r.knowledge_at or not exists(
       select 1 from coverage_limits c where c.coverage_id=e.coverage_id and c.benefit_ref=e.benefit_ref and c.program_ref=h.program_ref)))
       or exists(select 1 from run_limits j join limit_accounts z using(account_ref)
       where j.run_id=selected_run and j.target_usage is distinct from
       (select sum(h.usage_qty) from limit_bases h where h.run_id=j.run_id and h.program_ref=z.program_ref
       and h.basis_on>=z.valid_from and h.basis_on<z.valid_until))
       then raise exception 'Limit source period mismatch'; end if;
    if exists(select 1 from (select account_ref from v_required_accounts where run_id=selected_run) v
       full join (select account_ref from run_limits where run_id=selected_run) j using(account_ref)
       where v.account_ref is null or j.account_ref is null)
       or exists(select 1 from run_limits j join limit_accounts a using(account_ref) join limit_programs p using(program_ref)
          where j.run_id=selected_run and ((p.unit_code='COUNT' and j.target_usage<>trunc(j.target_usage))
            or (j.target_usage<>0 and exists(select 1 from claim_decisions where decision_id=new.decision_id and decision_code='DENIED')))) then
        raise exception 'Invalid target usage';
    end if;
    if exists(select 1 from (select * from v_required_movements where decision_id=new.decision_id) v
       full join (select * from limit_movements where decision_id=new.decision_id) m using(account_ref)
       where v.required_delta is distinct from m.delta_amount) then
        raise exception 'Post each account difference, including released periods';
    end if;
    if exists(select 1 from v_required_movements v join limit_accounts a using(account_ref)
       cross join lateral (select sum(m.delta_amount) used from limit_movements m
                            where m.account_ref=a.account_ref) x
       where v.decision_id=new.decision_id and (x.used<0 or x.used>a.ceiling)) then
        raise exception 'Limit outside allowed range';
    end if;
    return null;
end;
$$;

create function validate_period() returns trigger language plpgsql as $$
begin
    if exists (select 1 from benefit_eligibility_periods p where p.run_id = new.run_id
        and daterange(p.valid_from,p.valid_until,'[)') && daterange(new.valid_from,new.valid_until,'[)')) then
        raise exception 'Overlapping eligibility';
    end if;
    return new;
end;
$$;
create trigger period_overlap before insert on benefit_eligibility_periods
for each row execute function validate_period();

create function check_due_period() returns trigger language plpgsql as $$
declare
    rid uuid;
begin
    select d.run_id into strict rid from awarded_benefits b join claim_decisions d using(decision_id)
    where b.benefit_id = new.benefit_id;
    if exists(select 1 from benefit_eligibility_periods where run_id=rid)
       and (new.entitlement_on is null or not exists(select 1 from benefit_eligibility_periods where run_id=rid
          and state_code <> 'SUSPENDED' and daterange(valid_from,valid_until,'[)') @> new.entitlement_on)) then
        raise exception 'Installment outside eligible period';
    end if;
    return new;
end;
$$;
create trigger eligible_due before insert on benefit_installments
for each row execute function check_due_period();

create view v_decision_delta as
select d.decision_id, r.review_unit_id,
       coalesce(d.cash_entitlement,0) - coalesce(p.cash_entitlement,0) as delta_amount
from claim_decisions d join claim_calculations r using(run_id)
left join claim_decisions p on p.decision_id=d.prior_decision_id;

create function reconcile_decision() returns trigger language plpgsql as $$
declare
    did uuid;
    target uuid;
    delta numeric;
    raised numeric;
    cut numeric;
    debt numeric;
begin
    if tg_table_name = 'benefit_installments' then
        select decision_id into strict did from awarded_benefits where benefit_id=new.benefit_id;
    else
        did := new.decision_id;
    end if;
    select review_unit_id,delta_amount into strict target,delta from v_decision_delta where decision_id=did;
    select coalesce(sum(i.approved_amount),0) into raised
    from awarded_benefits b join benefit_installments i using(benefit_id) where b.decision_id=did;
    select coalesce(sum(r.expected_amount),0) into debt
    from decision_recoveries x join claim_recoveries r using(recovery_id) where x.decision_id=did;
    select coalesce(-sum(a.amount),0) into cut
    from decision_offsets x join settlement_adjustments a using(allocation_id,adjustment_ref) where x.decision_id=did;
    if exists (select 1 from decision_offsets x join settlement_adjustments a using(allocation_id,adjustment_ref)
        join benefit_allocations l using(allocation_id) join benefit_installments i using(installment_id)
        join awarded_benefits b using(benefit_id) join claim_decisions old_d on old_d.decision_id=b.decision_id
        join claim_calculations r on r.run_id=old_d.run_id join claim_decisions d on d.decision_id=x.decision_id
        where x.decision_id=did and (r.review_unit_id<>target or old_d.decided_at>=d.decided_at
          or a.amount>=0 or a.adjustment_code<>'REVISION')) then
        raise exception 'Invalid revision offset';
    end if;
    if raised + coalesce((select sum(amount) from recovery_releases where decision_id=did),0) - cut - debt <> delta then
        raise exception 'Revision delta must equal installments or offsets plus claim_recoveries';
    end if;
    return null;
end;
$$;

create view v_allocation_balance as
with held as (
    select l.allocation_id,sum(l.reserved_amount) as reserved,sum(l.interest_amount) as held_interest
    from instruction_lines l
    where not exists (select 1 from payouts p where p.instruction_id=l.instruction_id)
      and not exists (select 1 from payment_events e where e.instruction_id=l.instruction_id
                      and e.state_code in ('FAILED','CANCELLED'))
    group by l.allocation_id
)
select a.*,coalesce(h.reserved,0) as in_transit,
       a.outstanding-coalesce(h.reserved,0) as available,
       coalesce(h.reserved-h.held_interest,0) as principal_pending,
       a.principal_open-coalesce(h.reserved-h.held_interest,0) as principal_available,
       a.interest_open-coalesce(h.held_interest,0) as interest_available
from v_allocation_posted a left join held h using(allocation_id);

create function payment_guard() returns trigger language plpgsql as $$
declare
    inst uuid;
    aid uuid;
begin
    if tg_table_name='settlement_adjustments' then
        aid := new.allocation_id;
        if new.adjustment_code='REVISION' and not exists (select 1 from decision_offsets x
           where x.allocation_id=aid and x.adjustment_ref=new.adjustment_ref) then
           raise exception 'Unlinked revision';
        end if;
    elsif tg_table_name in ('payout_lines','payout_reversals') then
        select instruction_id into strict inst from payouts where payment_ref=new.payment_ref;
    else
        inst := new.instruction_id;
    end if;
    if inst is not null then
        if not exists(select 1 from instruction_lines where instruction_id=inst) then
            raise exception 'Empty payment instruction';
        end if;
        if exists(select 1 from instruction_lines l join benefit_allocations a using(allocation_id)
           join payment_instructions q using(instruction_id) where q.instruction_id=inst and q.payee_id<>a.beneficiary_id
           and not exists(select 1 from collection_authorities w where w.instruction_id=inst and w.allocation_id=a.allocation_id)) then
            raise exception 'Missing collection authority';
        end if;
        if exists (select 1 from payouts p join payment_instructions q using(instruction_id)
            where p.instruction_id=inst and (p.payee_id<>q.payee_id or p.currency_code<>q.currency_code
               or p.paid_amount<>q.requested_amount
               or exists(select 1 from payment_events e where e.instruction_id=inst
                  and e.state_code in ('FAILED','CANCELLED'))
               or exists(select 1 from instruction_lines l where l.instruction_id=inst
                  and not exists(select 1 from payout_lines x where x.payment_ref=p.payment_ref
                   and x.allocation_id=l.allocation_id and x.settled_amount=l.reserved_amount)))) then
            raise exception 'Payment mismatch or cancelled instruction';
        end if;
        if exists (select 1 from payment_instructions q join instruction_lines l using(instruction_id)
           join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
           join awarded_benefits b using(benefit_id) join claim_decisions d using(decision_id)
           join claim_calculations r using(run_id) join claim_review_units e using(review_unit_id)
           join policy_claims c using(claim_id) where q.instruction_id=inst
           group by q.requested_amount,q.currency_code
           having count(distinct c.currency_code)>1 or
             (min(c.currency_code)=q.currency_code and sum(l.reserved_amount)<>q.requested_amount)) then
            raise exception 'Incorrect amount or mixed source currencies';
        end if;
    end if;
    if exists (select 1 from v_allocation_balance v where (v.principal_available<0 or v.interest_available<0 or v.net_interest_paid<0)
        and (v.allocation_id=aid or exists (select 1 from instruction_lines l
            where l.instruction_id=inst and l.allocation_id=v.allocation_id))) then
        raise exception 'Allocation overcommitted';
    end if;
    return null;
end;
$$;

create function payment_sequence() returns trigger language plpgsql as $$
begin
    if exists (select 1 from payment_events where instruction_id=new.instruction_id
                and state_code in ('FAILED','CANCELLED')) then
        raise exception 'Terminal failure or cancellation';
    end if;
    if tg_table_name='payment_events' then
        if new.event_no <> (select coalesce(max(event_no),0)+1 from payment_events
                            where instruction_id=new.instruction_id)
           or (new.state_code in ('FAILED','CANCELLED') and new.reason is null) then
            raise exception 'Invalid payment sequence or missing reason';
        end if;
    elsif exists(select 1 from payment_events where instruction_id=new.instruction_id)
       or exists(select 1 from payouts where instruction_id=new.instruction_id) then
        raise exception 'Instruction already sent';
    end if;
    return new;
end;
$$;
create trigger event_sequence before insert on payment_events
for each row execute function payment_sequence();
create trigger freeze_instruction before insert on instruction_lines
for each row execute function payment_sequence();

create function check_encounter() returns trigger language plpgsql as $$
begin
    if tg_table_name='medical_encounters' then
        if new.encounter_type<>old.encounter_type or new.incident_party_id<>old.incident_party_id then
            raise exception 'Encounter context is immutable';
        end if;
    elsif tg_table_name='medical_receipts' then
        if new.incident_party_id<>old.incident_party_id then
            raise exception 'Receipt context is immutable';
        end if;
    elsif tg_table_name='receipt_line_encounters' then
        if not exists (select 1 from medical_receipts r join medical_encounters e using(incident_party_id)
            where r.receipt_ref=new.receipt_ref and e.encounter_id=new.encounter_id) then
            raise exception 'Receipt and encounter context mismatch';
        end if;
    elsif not exists(select 1 from medical_encounters where encounter_id=new.encounter_id
                      and encounter_type='INPATIENT') then
        raise exception 'Inpatient encounter required';
    end if;
    return new;
end;
$$;

create view v_receipt_care as
with facts as (
    select r.receipt_ref,l.line_no,e.encounter_id,e.encounter_type,
           coalesce(e.encounter_type,l.reported_care_code) as care,
           e.incident_party_id<>r.incident_party_id as mismatch
    from medical_receipts r left join receipt_lines l using(receipt_ref)
    left join receipt_line_encounters x using(receipt_ref,line_no)
    left join medical_encounters e using(encounter_id)
)
select receipt_ref,
    case when bool_or(care='INPATIENT') and bool_or(care<>'INPATIENT') then 'MIXED'
         when bool_or(care is null) then 'UNKNOWN'
         when bool_or(care='INPATIENT') then 'INPATIENT'
         else 'NON_INPATIENT' end as care_scope,
    count(distinct encounter_id) filter(where encounter_type='INPATIENT') as stay_count,
    count(distinct line_no) filter(where encounter_id is null) as unresolved_lines,
    count(distinct line_no) filter(where mismatch) as mismatched_lines
from facts group by receipt_ref;

create function check_principal() returns trigger language plpgsql as $$
begin
    if (select sum(principal) from benefit_allocations where installment_id=new.installment_id)
       is distinct from (select approved_amount from benefit_installments where installment_id=new.installment_id) then
        raise exception 'Incomplete or excessive principal allocation';
    end if;
    return null;
end;
$$;

create trigger iso_claim_decisions before insert on claim_decisions
for each row execute function require_serializable();

create trigger guard_run_claim_decisions before insert on claim_decisions
for each row execute function guard_run();

create trigger iso_run_incidents before insert on run_incidents
for each row execute function require_serializable();

create trigger guard_run_run_incidents before insert on run_incidents
for each row execute function guard_run();

create trigger iso_run_evidence before insert on run_evidence
for each row execute function require_serializable();

create trigger guard_run_run_evidence before insert on run_evidence
for each row execute function guard_run();

create trigger iso_run_group_basis before insert on run_group_basis
for each row execute function require_serializable();

create trigger guard_run_run_group_basis before insert on run_group_basis
for each row execute function guard_run();

create trigger iso_calculation_inputs before insert on calculation_inputs
for each row execute function require_serializable();

create trigger guard_run_calculation_inputs before insert on calculation_inputs
for each row execute function guard_run();

create trigger iso_calculation_items before insert on calculation_items
for each row execute function require_serializable();

create trigger guard_run_calculation_items before insert on calculation_items
for each row execute function guard_run();

create trigger iso_calculation_adjustments before insert on calculation_adjustments
for each row execute function require_serializable();

create trigger guard_run_calculation_adjustments before insert on calculation_adjustments
for each row execute function guard_run();

create trigger iso_benefit_eligibility_periods before insert on benefit_eligibility_periods
for each row execute function require_serializable();

create trigger guard_run_benefit_eligibility_periods before insert on benefit_eligibility_periods
for each row execute function guard_run();

create trigger iso_claim_review_units before insert or update on claim_review_units
for each row execute function require_serializable();

create trigger guard_run_claim_review_units before update on claim_review_units
for each row execute function guard_run();

create trigger iso_review_unit_claimants before insert or delete on review_unit_claimants
for each row execute function require_serializable();

create trigger guard_run_review_unit_claimants before insert or delete on review_unit_claimants
for each row execute function guard_run();

create trigger iso_review_unit_incidents before insert or delete on review_unit_incidents
for each row execute function require_serializable();

create trigger guard_run_review_unit_incidents before insert or delete on review_unit_incidents
for each row execute function guard_run();

create constraint trigger check_limits_claim_decisions after insert on claim_decisions deferrable initially deferred
for each row execute function check_limits();

create trigger iso_limit_movements before insert on limit_movements
for each row execute function require_serializable();

create constraint trigger check_limits_limit_movements after insert on limit_movements deferrable initially deferred
for each row execute function check_limits();

create trigger iso_decision_recoveries before insert on decision_recoveries
for each row execute function require_serializable();

create constraint trigger check_limits_decision_recoveries after insert on decision_recoveries deferrable initially deferred
for each row execute function check_limits();

create constraint trigger reconcile_decision_claim_decisions after insert on claim_decisions deferrable initially deferred
for each row execute function reconcile_decision();

create trigger iso_benefit_installments before insert on benefit_installments
for each row execute function require_serializable();

create constraint trigger reconcile_decision_benefit_installments after insert on benefit_installments deferrable initially deferred
for each row execute function reconcile_decision();

create constraint trigger reconcile_decision_decision_recoveries after insert on decision_recoveries deferrable initially deferred
for each row execute function reconcile_decision();

create trigger iso_decision_offsets before insert on decision_offsets
for each row execute function require_serializable();

create constraint trigger reconcile_decision_decision_offsets after insert on decision_offsets deferrable initially deferred
for each row execute function reconcile_decision();

create trigger iso_benefit_allocations before insert on benefit_allocations
for each row execute function require_serializable();

create constraint trigger check_principal_benefit_allocations after insert on benefit_allocations deferrable initially deferred
for each row execute function check_principal();

create constraint trigger check_principal_benefit_installments after insert on benefit_installments deferrable initially deferred
for each row execute function check_principal();

create trigger iso_payment_instructions before insert on payment_instructions
for each row execute function require_serializable();

create constraint trigger payment_guard_payment_instructions after insert on payment_instructions deferrable initially deferred
for each row execute function payment_guard();

create trigger iso_instruction_lines before insert on instruction_lines
for each row execute function require_serializable();

create constraint trigger payment_guard_instruction_lines after insert on instruction_lines deferrable initially deferred
for each row execute function payment_guard();

create trigger iso_payment_events before insert on payment_events
for each row execute function require_serializable();

create constraint trigger payment_guard_payment_events after insert on payment_events deferrable initially deferred
for each row execute function payment_guard();

create trigger iso_payouts before insert on payouts
for each row execute function require_serializable();

create constraint trigger payment_guard_payouts after insert on payouts deferrable initially deferred
for each row execute function payment_guard();

create trigger iso_payout_lines before insert on payout_lines
for each row execute function require_serializable();

create constraint trigger payment_guard_payout_lines after insert on payout_lines deferrable initially deferred
for each row execute function payment_guard();

create trigger iso_payout_reversals before insert on payout_reversals
for each row execute function require_serializable();

create constraint trigger payment_guard_payout_reversals after insert on payout_reversals deferrable initially deferred
for each row execute function payment_guard();

create trigger iso_settlement_adjustments before insert on settlement_adjustments
for each row execute function require_serializable();

create constraint trigger payment_guard_settlement_adjustments after insert on settlement_adjustments deferrable initially deferred
for each row execute function payment_guard();

create trigger check_encounter_medical_receipts before update on medical_receipts
for each row execute function check_encounter();

create trigger check_encounter_medical_encounters before update on medical_encounters
for each row execute function check_encounter();

create trigger check_encounter_receipt_line_encounters before insert on receipt_line_encounters
for each row execute function check_encounter();

create trigger check_encounter_item_stays before insert on item_stays
for each row execute function check_encounter();

create trigger check_encounter_ward_segments before insert or update on ward_segments
for each row execute function check_encounter();

create trigger iso_claim_calculations before insert on claim_calculations
for each row execute function require_serializable();

create trigger iso_coverage_limits before insert on coverage_limits
for each row execute function require_serializable();

create trigger iso_group_enrollments before insert on group_enrollments
for each row execute function require_serializable();

create trigger iso_party_assignments before insert on party_assignments
for each row execute function require_serializable();

create function verify_contract_link() returns trigger language plpgsql as $$
declare
    other_id uuid;
begin
    if tg_table_name='coverage_relations' then
        other_id := new.related_coverage_id;
        if exists (with recursive path(id) as (
            select other_id union
            select r.related_coverage_id from coverage_relations r join path p on p.id=r.coverage_id
        ) select 1 from path where id=new.coverage_id) then
            raise exception 'Cyclic coverage dependency';
        end if;
    else
        other_id := new.modifier_id;
        if not exists (select 1 from coverage_relations where coverage_id=other_id
            and related_coverage_id=new.coverage_id and relation_code='MODIFIES') then
            raise exception 'Missing modifier relationship';
        end if;
    end if;
    if not exists (select 1 from policy_coverages a join policy_coverages b using(policy_version_ref)
                   where a.coverage_id=new.coverage_id and b.coverage_id=other_id) then
        raise exception 'Different policy versions';
    end if;
    return new;
end;
$$;

create function coverage_status(cid uuid, day_on date, cutoff timestamptz)
returns text language sql stable as $$
    select status_code from coverage_effectivity
    where coverage_id=cid and effective_on<=day_on and recorded_at<=cutoff
    order by effective_on desc,recorded_at desc limit 1
$$;

create view v_unreviewed_benefits as
select t.claim_id,t.subject_id,b.coverage_id,b.benefit_ref,o.occurrence_ref
from claim_targets t join policy_claims c using(claim_id)
join policy_coverages g using(policy_version_ref)
join benefit_subjects b on b.coverage_id=g.coverage_id and b.subject_id=t.subject_id
left join benefit_occurrences o on o.claim_id=t.claim_id and o.subject_id=t.subject_id
 and o.coverage_id=b.coverage_id and o.benefit_ref=b.benefit_ref
where not exists (select 1 from claim_review_units e where e.claim_id=t.claim_id
    and e.subject_id=t.subject_id and e.coverage_id=b.coverage_id and e.benefit_ref=b.benefit_ref
    and e.occurrence_ref=o.occurrence_ref);

create view v_item_decisions as
select e.claim_id,e.review_unit_id,e.subject_id,g.coverage_ref,e.benefit_ref,e.occurrence_ref,b.benefit_code,
       ev.state_code,d.decision_id,d.decision_code,d.cash_entitlement,d.reviewer_ref,d.decided_at
from claim_review_units e join policy_coverages g using(coverage_id)
join coverage_benefits b using(coverage_id,benefit_ref)
left join lateral (select state_code from review_unit_events x where x.review_unit_id=e.review_unit_id
                   order by event_no desc limit 1) ev on true
left join lateral (select a.* from claim_calculations r join claim_decisions a using(run_id)
                   where r.review_unit_id=e.review_unit_id order by a.decided_at desc limit 1) d on true;

create function verify_run_basis() returns trigger language plpgsql as $$
declare
    r claim_calculations%rowtype;
    e claim_review_units%rowtype;
    last_step run_reviews%rowtype;
    code text;
    calculated numeric;
begin
    select * into strict r from claim_calculations where run_id=new.run_id;
    select * into strict e from claim_review_units where review_unit_id=r.review_unit_id;
    if not exists (select 1 from benefit_rules b where b.coverage_id=e.coverage_id
       and b.benefit_ref=e.benefit_ref and b.rule_version_id=r.rule_version_id) then
        raise exception 'Rule unavailable for this benefit';
    end if;
    code := coverage_status(e.coverage_id,run_day(r.run_id,'COVERAGE'),r.knowledge_at);
    if code is null or (code<>'ACTIVE' and new.decision_code<>'DENIED') then
        raise exception 'Missing or inactive coverage';
    end if;
    if exists(select 1 from benefit_term_applications t where t.coverage_id=e.coverage_id
      and t.benefit_ref=e.benefit_ref and coverage_status(t.modifier_id,run_day(r.run_id,'COVERAGE'),r.knowledge_at) is null) then
        raise exception 'Unknown modifier status';
    end if;
    if exists(select 1 from group_exclusions z where z.run_id=r.run_id) and
        (new.decision_code<>'DENIED' or not exists(select 1 from run_evidence x where x.run_id=r.run_id)) then
        raise exception 'Negative eligibility requires denial and evidence';
    end if;
    select * into last_step from run_reviews x where x.run_id=r.run_id order by step_no desc limit 1;
    if not found or last_step.result_code<>'AUTHORIZED' or last_step.actor_ref<>new.reviewer_ref
        or exists(select 1 from run_reviews x where x.run_id=r.run_id
                  and (x.reviewed_at>new.decided_at or x.reviewed_at<r.calculated_at)) then
        raise exception 'Invalid final authority';
    end if;
    select suggested_amount into calculated from v_calculation_totals v where v.run_id=r.run_id;
    if new.cash_entitlement is not null and (calculated is null or calculated<>new.cash_entitlement)
       or new.cash_entitlement is null and coalesce(calculated,0)<>0 then
        raise exception 'Reconcile full award with calculated total and documented calculation changes';
    end if;

    if exists(select 1 from review_unit_incidents x where x.review_unit_id=e.review_unit_id and not exists
         (select 1 from run_incidents ri join incident_revisions v using(revision_id)
          where ri.run_id=r.run_id and v.incident_id=x.incident_id)) then
        raise exception 'Missing incident version';
    end if;
    return new;
end;
$$;

create function check_revision_source() returns trigger language plpgsql as $$
begin
    if tg_table_name='incident_revisions' then
        if not exists(select 1 from revision_evidence where revision_id=new.revision_id) then
            raise exception 'Missing incident evidence';
        end if;
        return null;
    end if;
    if exists(select 1 from run_incidents where revision_id=new.revision_id) then
        raise exception 'Incident basis already used';
    end if;
    if tg_table_name='revision_evidence' then
        if not exists(select 1 from incident_revisions v join evidence_records s
          on s.received_at<=v.recorded_at where v.revision_id=new.revision_id and s.evidence_id=new.evidence_id) then
            raise exception 'Future evidence';
        end if;
    end if;
    return new;
end;
$$;

create function verify_review() returns trigger language plpgsql as $$
begin
    if tg_table_name='review_cases' then
        if new.review_kind='APPEAL' and not exists(select 1 from review_decisions where review_id=new.review_id) then
            raise exception 'Appeal needs a prior decision';
        end if;
    elsif tg_table_name='review_decisions' then
        if not exists(select 1 from claim_decisions d join claim_calculations r using(run_id)
           join review_cases x using(review_unit_id) where d.decision_id=new.decision_id
           and x.review_id=new.review_id and d.decided_at<=x.opened_at) then
            raise exception 'Wrong decision for review';
        end if;
    elsif not exists(select 1 from review_cases where review_id=new.review_id and opened_at<=new.closed_at) then
        raise exception 'Invalid review end';
    end if;
    return null;
end;
$$;

create unique index one_person_scope on limit_scopes(party_id) where scope_kind='PERSON';

create function protect_observation7() returns trigger language plpgsql as $$
begin
 if exists(select 1 from assessment_observations where assessment_id=old.assessment_id) then raise exception 'Referenced observation'; end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$$;
create trigger sealed_measure before update or delete on assessment_results for each row execute function protect_observation7();
create trigger sealed_test before update or delete on assessments for each row execute function protect_observation7();
create function protect_procedure7() returns trigger language plpgsql as $$
begin
 if exists(select 1 from assessment_procedures where procedure_id=old.procedure_id) or
    exists(select 1 from review_candidates where procedure_id=old.procedure_id) then raise exception 'Procedure in use'; end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$$;
create trigger sealed_procedure before update or delete on procedures for each row execute function protect_procedure7();
create view v_period_postings as
select x.decision_id,a.beneficiary_id,i.obligation_id,sum(x.qty) as booked,
       sum(greatest(x.qty,0)) as increases
from (
 select b.decision_id,a.allocation_id,a.principal as qty
 from awarded_benefits b join benefit_installments i using(benefit_id) join benefit_allocations a using(installment_id)
 union all select x.decision_id,x.allocation_id,j.amount
 from decision_offsets x join settlement_adjustments j using(allocation_id,adjustment_ref)
 union all select d.decision_id,s.allocation_id,-s.amount from decision_recoveries d join recovery_sources s using(recovery_id)
 union all select decision_id,allocation_id,amount from recovery_releases
) x join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
group by x.decision_id,a.beneficiary_id,i.obligation_id;

create view v_current_deadlines as
select distinct on(c.review_unit_id,p.purpose) c.review_unit_id,c.complete_on,p.*
from claim_deadlines p join completeness_assessments c using(completeness_id)
where not exists(select 1 from completeness_assessments x where x.review_unit_id=c.review_unit_id and x.assessed_at>c.assessed_at)
 and (p.purpose='REVIEW' or not exists(select 1 from document_requirements d left join requirement_assessments z using(requirement_id)
   where d.review_unit_id=c.review_unit_id and (d.requested_at>c.assessed_at or z.assessed_at>c.assessed_at)))
order by c.review_unit_id,p.purpose,p.assessed_at desc;
create view v_interest_history as
select d.*,c.allocation_id,p.starts_on,c.until_on,
 d.amount-lag(d.amount,1,0::numeric) over(partition by c.allocation_id order by d.decided_at) as delta
from late_interest_decisions d join late_interest_calculations c using(calculation_id)
join claim_deadlines p using(deadline_id);

create function check_interest7() returns trigger language plpgsql as $$
declare
 v v_interest_history%rowtype;
 k uuid;
begin
 if tg_table_name='settlement_authorizations' then
    if new.adjustment_code='INTEREST' and not exists(select 1 from late_interest_decisions where authorization_ref=new.authorization_ref)
    then raise exception 'Unlinked interest authorization'; end if;
    return null;
 end if;
 k:=new.calculation_id;
 select * into strict v from v_interest_history where calculation_id=k;
 if exists(select 1 from v_interest_history h where h.allocation_id=v.allocation_id and h.calculation_id<>k and h.decided_at>=v.decided_at)
 or not exists(
 select 1 from late_interest_calculations c join claim_deadlines p using(deadline_id)
 join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
 join awarded_benefits b using(benefit_id) join claim_decisions d using(decision_id) join decision_seals s using(decision_id)
 join claim_calculations r using(run_id) join claim_review_units e using(review_unit_id)
 join benefit_deadline_rules z on z.coverage_id=e.coverage_id and z.benefit_ref=e.benefit_ref and z.rule_ref=p.rule_ref
 join evidence_records f on f.evidence_id=c.evidence_id
 join completeness_assessments ca on ca.completeness_id=p.completeness_id and ca.review_unit_id=e.review_unit_id
 where c.calculation_id=k and p.purpose='PAYMENT' and p.assessed_at<=c.calculated_at and c.calculated_at<=v.decided_at
 and f.received_at<=c.calculated_at and s.sealed_at<=v.decided_at
 and exists(select 1 from deadline_evidence where deadline_id=p.deadline_id)
 and not exists(select 1 from deadline_evidence j join evidence_records y using(evidence_id)
     where j.deadline_id=p.deadline_id and y.received_at>p.assessed_at))
 then raise exception 'Interest version, evidence or applicable rule invalid'; end if;
 if exists(select 1 from late_interest_calculations newer join late_interest_calculations prior_c on prior_c.allocation_id=newer.allocation_id
    join late_interest_decisions prior_d on prior_d.calculation_id=prior_c.calculation_id
    where newer.calculation_id=k and prior_d.decided_at<v.decided_at and newer.calculated_at<prior_d.decided_at)
 or not exists(select 1 from late_interest_calculations c join v_current_deadlines t using(deadline_id) where c.calculation_id=k)
 or exists(select 1 from interest_suspensions h join evidence_records f using(evidence_id)
    join late_interest_calculations c on c.calculation_id=h.calculation_id
    where h.calculation_id=k and f.received_at>c.calculated_at)
 or exists(select 1 from interest_segments g join benefit_allocations a on a.allocation_id=v.allocation_id
    where g.calculation_id=k and (g.principal>a.principal-coalesce((select sum(y.principal_paid) from v_payment_parts y
    where y.allocation_id=a.allocation_id and y.paid_on<=g.from_on and (y.reversed_on is null or y.reversed_on>g.from_on)),0)
    or exists(select 1 from v_payment_parts y where y.allocation_id=a.allocation_id and y.principal_paid>0 and
      ((y.paid_on>g.from_on and y.paid_on<g.until_on) or (y.reversed_on>g.from_on and y.reversed_on<g.until_on)))))
 then raise exception 'Incorrect payment boundary, evidence or deadline'; end if;
 if exists(with spans as (
    select from_on,until_on from interest_segments where calculation_id=k
    union all select from_on,until_on from interest_suspensions where calculation_id=k
 ), ordered as (select *,lag(until_on,1,v.starts_on) over(order by from_on,until_on) as expected from spans)
 select 1 from ordered where expected<>from_on or until_on>v.until_on)
 or greatest(v.starts_on,v.until_on)<>coalesce((select max(t) from (
 select until_on as t from interest_segments where calculation_id=k
 union all select until_on from interest_suspensions where calculation_id=k) q),v.starts_on)
 or exists(select 1 from interest_segments g join benefit_allocations a on a.allocation_id=v.allocation_id
 where g.calculation_id=k and g.principal>a.principal)
 then raise exception 'Interest gap, overlap or principal excess'; end if;
 if v.amount<>coalesce((select sum(amount) from interest_segments where calculation_id=k),0) and v.reason is null
 then raise exception 'Explain interest override'; end if;
 if (v.delta=0)<>(v.authorization_ref is null) or (v.delta<>0 and not exists(
 select 1 from settlement_authorizations a join settlement_adjustments j on j.allocation_id=a.allocation_id and j.adjustment_ref=a.authorization_ref
 where a.authorization_ref=v.authorization_ref and a.allocation_id=v.allocation_id
 and a.adjustment_code='INTEREST' and a.amount=v.delta and j.amount=v.delta
 and ((v.delta>0 and a.accrual_from=v.starts_on and a.accrual_until=v.until_on) or (v.delta<0 and exists(select 1 from v_interest_history old_v where old_v.allocation_id=v.allocation_id and old_v.decided_at<v.decided_at and old_v.starts_on=a.accrual_from and old_v.until_on=a.accrual_until)))))
 then raise exception 'Post authorized cumulative interest difference exactly once'; end if;
 return null;
end;
$$;
create constraint trigger audit_interest after insert on late_interest_decisions deferrable initially deferred for each row execute function check_interest7();
create constraint trigger link_interest after insert on settlement_authorizations deferrable initially deferred for each row execute function check_interest7();

create function freeze7() returns trigger language plpgsql as $$
begin
 if tg_table_name in ('interest_segments','interest_suspensions') then
   if exists(select 1 from late_interest_decisions where calculation_id=new.calculation_id) then raise exception 'Interest sealed'; end if;
 elsif tg_table_name='deadline_evidence' then
   if exists(select 1 from late_interest_calculations where deadline_id=new.deadline_id) then raise exception 'Deadline used'; end if;
 elsif tg_table_name in ('run_assessments','limit_bases') then
   if exists(select 1 from claim_decisions where run_id=new.run_id) then raise exception 'Run used'; end if;
 elsif tg_table_name in ('period_rights','recovery_releases') then
   if exists(select 1 from decision_seals where decision_id=new.decision_id) then raise exception 'Decision sealed'; end if;
 elsif tg_table_name in ('review_candidates','candidate_results') then
   if (select state_code from claim_events where claim_id=new.claim_id order by event_no desc limit 1)='CLOSED' then raise exception 'Reopen claim'; end if;
 else
   if exists(select 1 from run_assessments where determination_id=new.determination_id) then raise exception 'Assessment used'; end if;
 end if;
 return new;
end;
$$;

create function lock_criteria7() returns trigger language plpgsql as $$
begin
 if exists(select 1 from claim_review_units e join claim_calculations r using(review_unit_id) join claim_decisions d using(run_id)
 where e.coverage_id=new.coverage_id and e.benefit_ref=new.benefit_ref) then raise exception 'Create a new product version'; end if;
 return new;
end;
$$;
create trigger criteria7 before insert on benefit_criteria for each row execute function lock_criteria7();
create trigger caps7 before insert on expense_caps for each row execute function lock_criteria7();
create view v_active_links as
select l.* from item_review_units l join claim_review_units e using(review_unit_id)
where coalesce((select a.result_code from coverage_assessments a where a.item_id=l.item_id and a.claim_id=e.claim_id
 order by assessed_at desc limit 1),'PENDING') not in ('WITHDRAWN','TRANSFERRED');

create view v_contract_units as
select e.review_unit_id,v.policy_ref,g.coverage_ref,e.benefit_ref,e.subject_id,e.occurrence_ref
from claim_review_units e join policy_coverages g using(coverage_id) join policy_versions v using(policy_version_ref);

create function review7() returns trigger language plpgsql as $$
declare
 r claim_calculations%rowtype;
 e claim_review_units%rowtype;
begin
 select * into strict r from claim_calculations where run_id=new.run_id;
 select * into strict e from claim_review_units where review_unit_id=r.review_unit_id;
 if not exists(select 1 from rule_conclusions q join evidence_records f on q.evidence_id=f.evidence_id
    left join decision_exceptions m on m.run_id=q.run_id left join evidence_records y on y.evidence_id=m.evidence_id
    where q.run_id=r.run_id and f.received_at<=r.calculated_at and coalesce(m.approved_code,q.outcome)=new.decision_code
    and (m.run_id is null or (y.received_at<=new.decided_at and m.approved_code<>q.outcome)))
 or exists(select 1 from run_assessments x join assessment_relations t on t.previous_id=x.determination_id
    join v_assessments c on c.determination_id=t.replacement_id
    where x.run_id=r.run_id and x.basis_role='CURRENT' and c.assessed_at<=r.knowledge_at
    and (t.relation_type in ('CORRECTION','REVOCATION') or
      (t.relation_type in ('PROGRESSION','REASSESSMENT') and c.effective_on<=run_day(r.run_id,'ASSESSMENT'))))
 or exists(select 1 from run_assessments x join assessment_diagnoses j using(determination_id)
    join benefit_eligibility_assessments c using(determination_id) join diagnosis_versions v using(fact_version_id)
    where x.run_id=r.run_id and x.basis_role='CURRENT' and (v.state_code='WITHDRAWN' or v.recorded_at>least(c.assessed_at,r.knowledge_at)
      or not exists(select 1 from diagnosis_sources h where h.fact_version_id=v.fact_version_id)
      or exists(select 1 from diagnosis_versions n where n.fact_ref=v.fact_ref and n.recorded_at>v.recorded_at and n.recorded_at<=r.knowledge_at)))
 then raise exception 'Rule exception or superseded basis'; end if;
 if not exists(select 1 from run_assessments where run_id=r.run_id)
 or exists(select 1 from benefit_criteria b where b.coverage_id=e.coverage_id and b.benefit_ref=e.benefit_ref
 and not exists(select 1 from run_assessments j join v_assessments a using(determination_id)
 where j.run_id=r.run_id and a.criterion_ref=b.criterion_ref and j.basis_role='CURRENT'))
 or exists(select 1 from v_assessments a where a.review_unit_id=e.review_unit_id
 and a.assessed_at<=r.knowledge_at and a.effective_on<=run_day(r.run_id,'ASSESSMENT')
 and (select count(*) from run_assessments j join v_assessments m using(determination_id)
 where j.run_id=r.run_id and m.assessment_case_id=a.assessment_case_id and j.basis_role='CURRENT')<>1)
 or exists(select 1 from run_assessments j join v_assessments a using(determination_id)
 where j.run_id=r.run_id and (a.review_unit_id<>e.review_unit_id or a.assessed_at>least(r.calculated_at,r.knowledge_at)
 or a.effective_on>run_day(r.run_id,'ASSESSMENT') or (j.basis_role='CURRENT' and a.result_code='REVOKED')
 or not exists(select 1 from run_assessments z join v_assessments cur using(determination_id)
 where z.run_id=r.run_id and z.basis_role='CURRENT' and cur.assessment_case_id=a.assessment_case_id
 and (j.basis_role not in ('PRIOR','BASELINE') or (a.assessed_at<cur.assessed_at and a.effective_on<=cur.effective_on)))
 or not exists(select 1 from benefit_criteria b where b.coverage_id=e.coverage_id and b.benefit_ref=e.benefit_ref and b.criterion_ref=a.criterion_ref)
 or not exists(select 1 from assessment_evidence h where h.determination_id=a.determination_id)
 or exists(select 1 from assessment_evidence h join evidence_records f using(evidence_id)
 where h.determination_id=a.determination_id and f.received_at>least(a.assessed_at,r.knowledge_at))))
 then raise exception 'Missing, duplicate, foreign or untimely finding'; end if;
 if exists(select 1 from run_assessments x join (
 select determination_id,incident_party_id from assessment_diagnoses join diagnosis_versions using(fact_version_id)
 union all select determination_id,incident_party_id from assessment_observations join assessments using(assessment_id)
 union all select determination_id,incident_party_id from assessment_procedures join procedures using(procedure_id)
 ) y using(determination_id) join incident_parties p on p.incident_party_id=y.incident_party_id
 where x.run_id=r.run_id and (((p.party_id=insured_person(e.review_unit_id) or exists(select 1 from affected_parties h join subject_liabilities l on l.subject_id=e.subject_id where h.review_unit_id=e.review_unit_id and h.incident_party_id=p.incident_party_id))) is not true or not exists(
 select 1 from run_incidents z join incident_revisions f using(revision_id) where z.run_id=r.run_id and f.incident_id=p.incident_id)))
 then raise exception 'Medical fact outside covered occurrence'; end if;
 if exists(select 1 from expense_caps where coverage_id=e.coverage_id and benefit_ref=e.benefit_ref)
 and coalesce(new.cash_entitlement,0)>coalesce((select sum(recognized) from run_expenses where run_id=r.run_id),0)
 then raise exception 'Indemnity exceeds accepted expenses'; end if;
 if exists(select 1 from v_contract_units a join v_contract_units b using(policy_ref,coverage_ref,benefit_ref,subject_id,occurrence_ref)
 join claim_calculations z on z.review_unit_id=b.review_unit_id join claim_decisions d on d.run_id=z.run_id
 where a.review_unit_id=e.review_unit_id and b.review_unit_id<>a.review_unit_id)
 then raise exception 'Reuse prior decision chain across claims'; end if;
 if exists(select 1 from run_identities h join identity_reviews j using(identity_entry_id,reviewed_at)
 where h.run_id=r.run_id and j.party_id is distinct from insured_person(e.review_unit_id)
 and not exists(select 1 from run_incidents z join incident_revisions f using(revision_id)
 join incident_parties p using(incident_id) where z.run_id=r.run_id and p.party_id=j.party_id)
 and not exists(select 1 from review_unit_claimants u where u.review_unit_id=e.review_unit_id and u.party_id=j.party_id)
 and not exists(select 1 from item_review_units l join item_parties u using(item_id) where l.review_unit_id=e.review_unit_id and u.party_id=j.party_id))
 then raise exception 'Unrelated identity'; end if;
 return new;
end;
$$;
create trigger review7 before insert on claim_decisions for each row execute function review7();

create view v_recovery_open as
select s.*,s.amount-coalesce((select sum(x.amount) from recovery_applications x join recovery_receipts h using(receipt_key)
 where h.recovery_id=s.recovery_id and x.payment_ref=s.payment_ref and x.allocation_id=s.allocation_id),0)
 -coalesce((select sum(y.amount) from recovery_releases y where y.recovery_id=s.recovery_id
 and y.payment_ref=s.payment_ref and y.allocation_id=s.allocation_id),0) as uncollected
from recovery_sources s;
create function check_release7() returns trigger language plpgsql as $$
begin
 if exists(select 1 from v_recovery_open where recovery_id=new.recovery_id and uncollected<0)
 or not exists(select 1 from decision_recoveries x join v_decision_delta a using(decision_id)
 join v_decision_delta b on b.decision_id=new.decision_id join claim_decisions p on p.decision_id=x.decision_id
 join claim_decisions q on q.decision_id=new.decision_id
 where x.recovery_id=new.recovery_id and a.review_unit_id=b.review_unit_id and p.decided_at<q.decided_at)
 or (select sum(amount) from recovery_releases where recovery_id=new.recovery_id and payment_ref=new.payment_ref
 and allocation_id=new.allocation_id)>(select amount from recovery_sources where recovery_id=new.recovery_id
 and payment_ref=new.payment_ref and allocation_id=new.allocation_id)
 or (select sum(amount) from recovery_releases where recovery_id=new.recovery_id)
 +coalesce((select sum(amount) from recovery_receipts where recovery_id=new.recovery_id),0)>
 (select expected_amount from claim_recoveries where recovery_id=new.recovery_id)
 then raise exception 'Invalid release of outstanding debt'; end if;
 return null;
end;
$$;
create constraint trigger release7 after insert on recovery_releases deferrable initially deferred for each row execute function check_release7();
create trigger write7 before update or delete on benefit_criteria for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on benefit_criteria for each row execute function require_serializable();
create trigger write7 before update or delete on criterion_outcomes for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on criterion_outcomes for each row execute function require_serializable();
create trigger write7 before update or delete on benefit_eligibility_assessments for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on benefit_eligibility_assessments for each row execute function require_serializable();
create trigger write7 before update or delete on assessment_evidence for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on assessment_evidence for each row execute function require_serializable();
create trigger write7 before update or delete on assessment_diagnoses for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on assessment_diagnoses for each row execute function require_serializable();
create trigger write7 before update or delete on assessment_procedures for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on assessment_procedures for each row execute function require_serializable();
create trigger write7 before update or delete on assessment_observations for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on assessment_observations for each row execute function require_serializable();
create trigger write7 before update or delete on run_assessments for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on run_assessments for each row execute function require_serializable();
create trigger write7 before update or delete on benefit_deadline_rules for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on benefit_deadline_rules for each row execute function require_serializable();
create trigger write7 before update or delete on claim_deadlines for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on claim_deadlines for each row execute function require_serializable();
create trigger write7 before update or delete on deadline_evidence for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on deadline_evidence for each row execute function require_serializable();
create trigger write7 before update or delete on late_interest_calculations for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on late_interest_calculations for each row execute function require_serializable();
create trigger write7 before update or delete on interest_suspensions for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on interest_suspensions for each row execute function require_serializable();
create trigger write7 before update or delete on interest_segments for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on interest_segments for each row execute function require_serializable();
create trigger write7 before update or delete on late_interest_decisions for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on late_interest_decisions for each row execute function require_serializable();
create trigger write7 before update or delete on period_rights for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on period_rights for each row execute function require_serializable();
create trigger write7 before update or delete on recovery_releases for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on recovery_releases for each row execute function require_serializable();
create trigger write7 before update or delete on limit_bases for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on limit_bases for each row execute function require_serializable();
create trigger write7 before update or delete on expense_caps for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on expense_caps for each row execute function require_serializable();
create trigger write7 before update or delete on review_candidates for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on review_candidates for each row execute function require_serializable();
create trigger write7 before update or delete on candidate_results for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on candidate_results for each row execute function require_serializable();
create trigger write7 before update or delete on affected_parties for each row execute function enforce_row_write_mode('APPEND');
create trigger iso7 before insert on affected_parties for each row execute function require_serializable();
create trigger freeze7 before insert on interest_segments for each row execute function freeze7();
create trigger freeze7 before insert on interest_suspensions for each row execute function freeze7();
create trigger freeze7 before insert on deadline_evidence for each row execute function freeze7();
create trigger freeze7 before insert on run_assessments for each row execute function freeze7();
create trigger freeze7 before insert on limit_bases for each row execute function freeze7();
create trigger freeze7 before insert on period_rights for each row execute function freeze7();
create trigger freeze7 before insert on recovery_releases for each row execute function freeze7();
create trigger freeze7 before insert on assessment_evidence for each row execute function freeze7();
create trigger freeze7 before insert on assessment_observations for each row execute function freeze7();
create trigger freeze7 before insert on assessment_diagnoses for each row execute function freeze7();
create trigger freeze7 before insert on assessment_procedures for each row execute function freeze7();
create trigger freeze7 before insert on review_candidates for each row execute function freeze7();
create trigger freeze7 before insert on candidate_results for each row execute function freeze7();

create view v_right_changes as
with rights as (
    select d.decision_id,f.beneficiary_id,coalesce(f.right_amount,0) as delta
    from claim_decisions d join beneficiary_findings f using(decision_id)
    union all
    select d.decision_id,f.beneficiary_id,-coalesce(f.right_amount,0)
    from claim_decisions d join beneficiary_findings f on f.decision_id=d.prior_decision_id
), moved as (
    select x.decision_id,a.beneficiary_id,x.amount as amount from recovery_releases x join benefit_allocations a using(allocation_id)
    union all
    select b.decision_id,a.beneficiary_id,a.principal as amount
    from benefit_allocations a join benefit_installments i using(installment_id) join awarded_benefits b using(benefit_id)
    union all
    select x.decision_id,a.beneficiary_id,j.amount
    from decision_offsets x join settlement_adjustments j using(allocation_id,adjustment_ref) join benefit_allocations a using(allocation_id)
    union all
    select x.decision_id,a.beneficiary_id,-s.amount
    from decision_recoveries x join recovery_sources s using(recovery_id) join benefit_allocations a using(allocation_id)
)
select decision_id,beneficiary_id,sum(delta) as right_delta,sum(amount) as booked_delta
from (select decision_id,beneficiary_id,delta,0::numeric as amount from rights
      union all select decision_id,beneficiary_id,0::numeric,amount from moved) u
group by decision_id,beneficiary_id;

create function check_money_source() returns trigger language plpgsql as $$
declare
    rid uuid;
begin
    if tg_table_name='payout_reversals' then
        if exists(select 1 from recovery_sources where payment_ref=new.payment_ref) then
            raise exception 'Payment already assigned to recovery';
        end if;
    elsif tg_table_name='reserve_reversals' then
        if exists(select 1 from reserve_reversals where original_ref=new.reversing_ref
                      or reversing_ref=new.original_ref) then
            raise exception 'Reused reversal';
        end if;
    elsif tg_table_name='recovery_receipts' then
        if (select sum(amount) from recovery_receipts where recovery_id=new.recovery_id)+coalesce((select sum(amount) from recovery_releases where recovery_id=new.recovery_id),0)>
           (select expected_amount from claim_recoveries where recovery_id=new.recovery_id) then
            raise exception 'Excess collections';
        end if;
    else
        rid := new.recovery_id;
        if exists(select 1 from claim_recoveries where recovery_id=rid and recovery_kind='OVERPAYMENT') then
            if not exists(select 1 from decision_recoveries where recovery_id=rid)
               or (select sum(amount) from recovery_sources where recovery_id=rid)
                  is distinct from (select expected_amount from claim_recoveries where recovery_id=rid) then
                raise exception 'Unsubstantiated debt';
            end if;
        end if;
        if exists(select 1 from recovery_sources s
            join decision_recoveries x using(recovery_id) join claim_decisions d on d.decision_id=x.decision_id
            join claim_calculations r on r.run_id=d.run_id
            join benefit_allocations a on a.allocation_id=s.allocation_id
            join benefit_installments i using(installment_id) join awarded_benefits b using(benefit_id)
            join claim_decisions original on original.decision_id=b.decision_id
            join claim_calculations old_run on old_run.run_id=original.run_id
            join v_payment_parts p on p.allocation_id=s.allocation_id and p.payment_ref=s.payment_ref
            where s.recovery_id=rid and (old_run.review_unit_id<>r.review_unit_id or original.decided_at>=d.decided_at
             or exists(select 1 from payout_reversals z where z.payment_ref=s.payment_ref)
             or (select sum(y.amount) from recovery_sources y where y.payment_ref=s.payment_ref
                 and y.allocation_id=s.allocation_id)-coalesce((select sum(z.amount) from recovery_releases z where z.payment_ref=s.payment_ref and z.allocation_id=s.allocation_id),0)>p.principal_paid)) then
            raise exception 'Invalid recovered payment';
        end if;
        if exists(select 1 from recovery_sources s where s.recovery_id=rid)
            and not exists(select 1 from decision_recoveries where recovery_id=rid) then
            raise exception 'No revision for payment recovery';
        end if;
    end if;
    return null;
end;
$$;

create function check_expenses() returns trigger language plpgsql as $$
begin
    if tg_table_name='run_expenses' then
        if new.recognized>(select amount from expense_splits where receipt_ref=new.receipt_ref
          and line_no=new.line_no and encounter_id=new.encounter_id) then
            raise exception 'Expense exceeds split';
        end if;
    else
        if (select sum(amount) from expense_splits where receipt_ref=new.receipt_ref and line_no=new.line_no)
          >(select self_paid from receipt_lines where receipt_ref=new.receipt_ref and line_no=new.line_no) then
            raise exception 'Expense split exceeds original';
        end if;
    end if;
    return null;
end;
$$;

create view v_current_expenses as
select x.*,b.expense_pool as pool_ref from run_expenses x join claim_decisions d using(run_id)
join claim_calculations r using(run_id) join claim_review_units e using(review_unit_id)
join coverage_benefits b using(coverage_id,benefit_ref)
where d.decision_code in ('APPROVED','PARTIAL')
and not exists(select 1 from claim_decisions later where later.prior_decision_id=d.decision_id);

create function require_seal() returns trigger language plpgsql as $$
begin
    if not exists(select 1 from decision_seals where decision_id=new.decision_id) then
        raise exception 'Seal required in decision transaction';
    end if;
    return null;
end;
$$;

create function inspect_seal() returns trigger language plpgsql as $$
declare
    d claim_decisions%rowtype;
    target uuid;
begin
    select * into strict d from claim_decisions where decision_id=new.decision_id;
    select review_unit_id into strict target from claim_calculations where run_id=d.run_id;
    if d.prior_decision_id is not null and not exists(select 1 from decision_seals s where s.decision_id=d.prior_decision_id and s.sealed_at<=d.decided_at) then
        raise exception 'Seal prior determination before revision';
    end if;
    if new.sealed_at<d.decided_at or exists(select 1 from decision_evidence x
        join evidence_records s using(evidence_id) where x.decision_id=d.decision_id and s.received_at>d.decided_at)
       or exists(select 1 from decision_causes c where c.decision_id=d.decision_id and not exists
           (select 1 from run_incidents x join incident_revisions v using(revision_id)
            join revision_causes y using(revision_id) where x.run_id=d.run_id and v.incident_id=c.incident_id
            and y.cause_code=c.cause_code)) then
        raise exception 'Inconsistent evidence or cause';
    end if;
    if coalesce((select sum(right_amount) from beneficiary_findings where decision_id=d.decision_id),0)
       <> coalesce(d.cash_entitlement,0) or exists(select 1 from v_right_changes
          where decision_id=d.decision_id and right_delta<>booked_delta) then
        raise exception 'Beneficiary rights and postings disagree';
    end if;
    if exists(select 1 from v_current_expenses x join expense_splits s using(receipt_ref,line_no,encounter_id)
          where x.run_id=d.run_id and x.pool_ref is not null and
          (select sum(y.recognized) from v_current_expenses y where y.receipt_ref=x.receipt_ref
            and y.line_no=x.line_no and y.encounter_id=x.encounter_id and y.pool_ref=x.pool_ref)>s.amount) then
        raise exception 'Duplicate reimbursement';
    end if;
    if exists(select 1 from decision_recoveries x join claim_recoveries y using(recovery_id)
        where x.decision_id=d.decision_id and y.expected_amount is distinct from
           (select sum(s.amount) from recovery_sources s where s.recovery_id=y.recovery_id)) then
        raise exception 'Attach paid sources before sealing';
    end if;
    if exists(select 1 from awarded_benefits b where b.decision_id=d.decision_id and b.benefit_kind='WAIVER'
          and not exists(select 1 from premium_waivers w where w.benefit_id=b.benefit_id)) then
        raise exception 'Missing waiver';
    end if;
    if d.decision_code<>'DENIED' and coalesce(d.cash_entitlement,0)=0 and not exists
        (select 1 from awarded_benefits b where b.decision_id=d.decision_id and b.benefit_kind='WAIVER')
        and d.prior_decision_id is null then
        raise exception 'Empty initial award';
    end if;
    if exists(select 1 from decision_losses l where l.decision_id=d.decision_id
       and not exists(select 1 from review_unit_losses x where x.review_unit_id=target and x.loss_id=l.loss_id))
       or exists(select 1 from decision_losses l left join liability_shares h using(decision_id,loss_id)
         where l.decision_id=d.decision_id group by l.loss_id,l.liability_mode
         having (l.liability_mode='PROPORTIONAL' and coalesce(sum(h.share_ratio),0)<>1)
              or (l.liability_mode is distinct from 'PROPORTIONAL' and count(h.party_id)>0)) then
        raise exception 'Unrelated loss or invalid proportional shares';
    end if;
    return new;
end;
$$;

create function freeze_decision_set() returns trigger language plpgsql as $$
declare
    did uuid;
begin
    if tg_table_name in ('benefit_installments','premium_waivers') then
        select decision_id into strict did from awarded_benefits where benefit_id=new.benefit_id;
    elsif tg_table_name in ('benefit_allocations','installment_survival','installment_findings','installment_checks') then
        select b.decision_id into strict did from awarded_benefits b join benefit_installments i using(benefit_id)
        where i.installment_id=new.installment_id;
    else
        did := new.decision_id;
    end if;
    if exists(select 1 from decision_seals where decision_id=did) then
        raise exception 'Decision package sealed';
    end if;
    return new;
end;
$$;

create function check_claim_gate() returns trigger language plpgsql as $$
declare
    cid uuid;
    previous_state text;
    seq integer;
    latest_time timestamptz;
begin
    if tg_table_name in ('review_unit_events','review_cases','claim_calculations') then
        select claim_id into strict cid from claim_review_units where review_unit_id=new.review_unit_id;
    elsif tg_table_name='claim_decisions' then
        select e.claim_id into strict cid from claim_review_units e join claim_calculations r using(review_unit_id)
        where r.run_id=new.run_id;
    else
        cid := new.claim_id;
    end if;
    select state_code,event_no,occurred_at into previous_state,seq,latest_time
    from claim_events where claim_id=cid order by event_no desc limit 1;
    if tg_table_name='claim_events' then
        if new.event_no<>coalesce(seq,0)+1 or new.occurred_at<latest_time or
           (coalesce(previous_state='CLOSED',false)<>(new.state_code='REOPENED')) or
           (new.state_code='REOPENED' and new.reason is null) then
            raise exception 'Invalid claim sequence or reopening';
        end if;
        return new;
    end if;
    if previous_state='CLOSED' then raise exception 'Reopen claim first'; end if;
    if tg_table_name='claim_review_units' and tg_op='UPDATE' then
        if (to_jsonb(new)-'lock_version') is distinct from (to_jsonb(old)-'lock_version') then
            raise exception 'Recreate responsibility instead of changing contractual identity';
        end if;
    end if;
    if tg_table_name='review_unit_events' then
        select state_code,event_no,occurred_at into previous_state,seq,latest_time
        from review_unit_events where review_unit_id=new.review_unit_id order by event_no desc limit 1;
        if new.event_no<>coalesce(seq,0)+1 or new.occurred_at<latest_time
           or (new.state_code='NOT_APPLICABLE' and exists(select 1 from claim_calculations r join claim_decisions d using(run_id) where r.review_unit_id=new.review_unit_id))
           or (new.state_code in ('NOT_APPLICABLE','REOPENED') and new.reason is null)
           or (coalesce(previous_state in ('CLOSED','NOT_APPLICABLE'),false)<>(new.state_code='REOPENED')) then
            raise exception 'Invalid claim review unit transition';
        end if;
    elsif tg_table_name in ('claim_calculations','review_cases','claim_decisions') then
        if tg_table_name='claim_decisions' then
            select x.state_code into previous_state from claim_calculations r join review_unit_events x using(review_unit_id)
            where r.run_id=new.run_id order by x.event_no desc limit 1;
        else
            select state_code into previous_state from review_unit_events where review_unit_id=new.review_unit_id
            order by event_no desc limit 1;
        end if;
        if previous_state in ('CLOSED','NOT_APPLICABLE') then raise exception 'Reopen claim review unit first'; end if;
    end if;
    return new;
end;
$$;

create function check_completion() returns trigger language plpgsql as $$
declare
    cid uuid;
    eid uuid;
begin
    if tg_table_name='claim_events' then
        if new.state_code<>'CLOSED' then return null; end if;
        cid:=new.claim_id;
        if not exists(select 1 from coverage_assessments where claim_id=cid)
           and not exists(select 1 from claim_review_units where claim_id=cid) then
            raise exception 'Empty case';
        end if;
        if exists(select 1 from candidate_results h where h.claim_id=cid and h.reviewed_at>new.occurred_at)
          or exists(select 1 from review_candidates c left join (select distinct on(claim_id,coverage_id,benefit_ref,procedure_id) *
          from candidate_results where reviewed_at<=new.occurred_at
          order by claim_id,coverage_id,benefit_ref,procedure_id,reviewed_at desc) x using(claim_id,coverage_id,benefit_ref,procedure_id)
          where c.claim_id=cid and (x.claim_id is null or (x.review_unit_id is not null and not exists(
          select 1 from claim_review_units e where e.review_unit_id=x.review_unit_id and e.claim_id=c.claim_id and e.coverage_id=c.coverage_id and e.benefit_ref=c.benefit_ref))))
          or exists(select 1 from v_unreviewed_benefits where claim_id=cid)
           or exists(select 1 from v_item_decisions where claim_id=cid and
             coalesce(state_code,'OPEN') not in ('CLOSED','NOT_APPLICABLE')) then
            raise exception 'Unreviewed benefit items or open claim review unit';
        end if;
        if exists(with current_items as (
              select distinct on(item_id) item_id,result_code from coverage_assessments
              where claim_id=cid order by item_id,assessed_at desc
            ), linked as (
              select distinct l.item_id from v_active_links l join claim_review_units e using(review_unit_id)
              where e.claim_id=cid
            ) select 1 from current_items a full join linked l using(item_id)
              where a.result_code is null or a.result_code='PENDING'
              or (a.result_code='MATCHED')<>(l.item_id is not null)) then
            raise exception 'Unresolved or inconsistent request';
        end if;
    else
        if new.state_code not in ('CLOSED','NOT_APPLICABLE') then return null; end if;
        eid:=new.review_unit_id;
        select claim_id into strict cid from claim_review_units where review_unit_id=eid;
        if (new.state_code='CLOSED')<>exists(select 1 from claim_calculations r join claim_decisions d using(run_id)
            join decision_seals s using(decision_id) where r.review_unit_id=eid and s.sealed_at<=new.occurred_at
              and not exists(select 1 from claim_decisions f where f.prior_decision_id=d.decision_id)
              and not exists(select 1 from review_unit_events h where h.review_unit_id=eid and h.state_code='REOPENED'
              and h.event_no<new.event_no and h.occurred_at>d.decided_at and h.reopen_kind='REASSESS'))
            or (new.state_code='NOT_APPLICABLE' and exists(select 1 from v_active_links where review_unit_id=eid)) then
            raise exception 'Missing determination or improper exclusion';
        end if;
    end if;
    if exists(select 1 from claim_review_units e join claim_calculations r using(review_unit_id)
       join claim_decisions d using(run_id) join awarded_benefits b using(decision_id) join benefit_installments i using(benefit_id)
       join benefit_allocations a using(installment_id)
       where e.claim_id=cid and (eid is null or eid=e.review_unit_id)
       and not exists(select 1 from v_current_deadlines p join late_interest_calculations c using(deadline_id)
          join late_interest_decisions q using(calculation_id)
          where p.review_unit_id=e.review_unit_id and p.purpose='PAYMENT' and c.allocation_id=a.allocation_id
          and q.decided_at<=new.occurred_at and q.decided_at>=p.assessed_at
          and not exists(select 1 from late_interest_calculations w where w.allocation_id=a.allocation_id and w.calculated_at>c.calculated_at
             and w.calculated_at<=new.occurred_at)
          and not exists(select 1 from claim_decisions newer join claim_calculations rr using(run_id)
             where rr.review_unit_id=e.review_unit_id and newer.decided_at>q.decided_at)
          and not exists(select 1 from v_payment_parts y where y.allocation_id=a.allocation_id and y.principal_paid>0
             and greatest(y.paid_on,y.reversed_on)>c.until_on)
          and not exists(select 1 from v_interest_history v where v.allocation_id=a.allocation_id and v.decided_at>q.decided_at)))
    then raise exception 'Resolve interest, including explicit zero, before closure'; end if;
    if exists(select 1 from review_cases x join claim_review_units e using(review_unit_id)
          where e.claim_id=cid and (eid is null or e.review_unit_id=eid)
          and not exists(select 1 from review_outcomes y where y.review_id=x.review_id))
       or exists(select 1 from claim_review_units e join claim_calculations r using(review_unit_id)
          join claim_decisions d using(run_id) join awarded_benefits b using(decision_id)
          join benefit_installments i using(benefit_id) join benefit_allocations a using(installment_id)
          join v_allocation_balance v using(allocation_id)
          where e.claim_id=cid and (eid is null or e.review_unit_id=eid)
          and (v.in_transit<>0 or v.outstanding<>0 or v.interest_receivable<>0))
       or exists(select 1 from claim_review_units e join claim_reserve_lines l using(review_unit_id)
          join reserve_movements m using(reserve_line_id) where e.claim_id=cid
          and (eid is null or e.review_unit_id=eid) group by l.reserve_line_id having sum(m.delta_amount)<>0) then
        raise exception 'Unresolved review, payment or reserve';
    end if;
    return null;
end;
$$;

create function gate_followup() returns trigger language plpgsql as $$
declare
    eid uuid;
begin
    if tg_table_name='coverage_effectivity' then
        if new.recorded_at>clock_timestamp() then raise exception 'Future recording'; end if;
        return new;
    elsif tg_table_name='payout_reversals' then
        if exists(select 1 from payout_lines p join benefit_allocations a using(allocation_id)
           join benefit_installments i using(installment_id) join awarded_benefits b using(benefit_id)
           join claim_decisions d using(decision_id) join claim_calculations r using(run_id)
           where p.payment_ref=new.payment_ref and
             (select state_code from review_unit_events where review_unit_id=r.review_unit_id order by event_no desc limit 1)
             in ('CLOSED','NOT_APPLICABLE')) then raise exception 'Reopen before reversal'; end if;
        return new;
    elsif tg_table_name in ('item_review_units','review_unit_losses') then
        eid:=case when tg_op='DELETE' then old.review_unit_id else new.review_unit_id end;
        if exists(select 1 from claim_calculations where review_unit_id=eid) then raise exception 'Association already used'; end if;
    elsif tg_table_name='reserve_movements' then
        select review_unit_id into strict eid from claim_reserve_lines where reserve_line_id=new.reserve_line_id;
    else
        select r.review_unit_id into strict eid from benefit_allocations a join benefit_installments i using(installment_id)
        join awarded_benefits b using(benefit_id) join claim_decisions d using(decision_id) join claim_calculations r using(run_id)
        where a.allocation_id=new.allocation_id;
    end if;
    if (select state_code from review_unit_events where review_unit_id=eid order by event_no desc limit 1)
         in ('CLOSED','NOT_APPLICABLE') then raise exception 'Reopen claim review unit first'; end if;
    if tg_op='DELETE' then return old; end if;
    return new;
end;
$$;

create trigger iso_coverage_relations before insert on coverage_relations
for each row execute function require_serializable();

create trigger v5_verify_contract_link_coverage_relations before insert on coverage_relations
for each row execute function verify_contract_link();

create trigger iso_benefit_term_applications before insert on benefit_term_applications
for each row execute function require_serializable();

create trigger v5_verify_contract_link_benefit_term_applications before insert on benefit_term_applications
for each row execute function verify_contract_link();

create trigger v5_verify_run_basis_claim_decisions before insert on claim_decisions
for each row execute function verify_run_basis();

create trigger iso_incident_revisions before insert on incident_revisions
for each row execute function require_serializable();

create constraint trigger v5_check_revision_source_incident_revisions after insert on incident_revisions deferrable initially deferred
for each row execute function check_revision_source();

create trigger iso_revision_evidence before insert on revision_evidence
for each row execute function require_serializable();

create trigger v5_check_revision_source_revision_evidence before insert on revision_evidence
for each row execute function check_revision_source();

create trigger iso_revision_causes before insert on revision_causes
for each row execute function require_serializable();

create trigger v5_check_revision_source_revision_causes before insert on revision_causes
for each row execute function check_revision_source();

create trigger iso_review_cases before insert on review_cases
for each row execute function require_serializable();

create constraint trigger v5_verify_review_review_cases after insert on review_cases deferrable initially deferred
for each row execute function verify_review();

create trigger iso_review_decisions before insert on review_decisions
for each row execute function require_serializable();

create constraint trigger v5_verify_review_review_decisions after insert on review_decisions deferrable initially deferred
for each row execute function verify_review();

create trigger iso_review_outcomes before insert on review_outcomes
for each row execute function require_serializable();

create constraint trigger v5_verify_review_review_outcomes after insert on review_outcomes deferrable initially deferred
for each row execute function verify_review();

create trigger iso_run_reviews before insert on run_reviews
for each row execute function require_serializable();

create trigger v5_guard_run_run_reviews before insert on run_reviews
for each row execute function guard_run();

create trigger iso_run_limits before insert on run_limits
for each row execute function require_serializable();

create trigger v5_guard_run_run_limits before insert on run_limits
for each row execute function guard_run();

create trigger iso_run_expenses before insert on run_expenses
for each row execute function require_serializable();

create trigger v5_guard_run_run_expenses before insert on run_expenses
for each row execute function guard_run();

create trigger iso_group_exclusions before insert on group_exclusions
for each row execute function require_serializable();

create trigger v5_guard_run_group_exclusions before insert on group_exclusions
for each row execute function guard_run();

create trigger iso_recovery_sources before insert on recovery_sources
for each row execute function require_serializable();

create constraint trigger v5_check_money_source_recovery_sources after insert on recovery_sources deferrable initially deferred
for each row execute function check_money_source();

create trigger iso_claim_recoveries before insert on claim_recoveries
for each row execute function require_serializable();

create constraint trigger v5_check_money_source_claim_recoveries after insert on claim_recoveries deferrable initially deferred
for each row execute function check_money_source();

create trigger iso_recovery_receipts before insert on recovery_receipts
for each row execute function require_serializable();

create constraint trigger v5_check_money_source_recovery_receipts after insert on recovery_receipts deferrable initially deferred
for each row execute function check_money_source();

create constraint trigger v5_check_money_source_decision_recoveries after insert on decision_recoveries deferrable initially deferred
for each row execute function check_money_source();

create constraint trigger v5_check_money_source_payout_reversals after insert on payout_reversals deferrable initially deferred
for each row execute function check_money_source();

create trigger iso_reserve_reversals before insert on reserve_reversals
for each row execute function require_serializable();

create constraint trigger v5_check_money_source_reserve_reversals after insert on reserve_reversals deferrable initially deferred
for each row execute function check_money_source();

create trigger iso_expense_splits before insert on expense_splits
for each row execute function require_serializable();

create trigger v5_check_expenses_expense_splits after insert on expense_splits
for each row execute function check_expenses();

create trigger v5_check_expenses_run_expenses after insert on run_expenses
for each row execute function check_expenses();

create trigger iso_receipt_lines before update on receipt_lines
for each row execute function require_serializable();

create trigger v5_check_expenses_receipt_lines after update on receipt_lines
for each row execute function check_expenses();

create constraint trigger v5_require_seal_claim_decisions after insert on claim_decisions deferrable initially deferred
for each row execute function require_seal();

create trigger iso_decision_seals before insert on decision_seals
for each row execute function require_serializable();

create trigger v5_inspect_seal_decision_seals before insert on decision_seals
for each row execute function inspect_seal();

create trigger iso_decision_deaths before insert on decision_deaths
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_decision_deaths before insert on decision_deaths
for each row execute function freeze_decision_set();

create trigger iso_decision_causes before insert on decision_causes
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_decision_causes before insert on decision_causes
for each row execute function freeze_decision_set();

create trigger iso_decision_findings before insert on decision_findings
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_decision_findings before insert on decision_findings
for each row execute function freeze_decision_set();

create trigger iso_decision_survival before insert on decision_survival
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_decision_survival before insert on decision_survival
for each row execute function freeze_decision_set();

create trigger iso_awarded_benefits before insert on awarded_benefits
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_awarded_benefits before insert on awarded_benefits
for each row execute function freeze_decision_set();

create trigger iso_premium_waivers before insert on premium_waivers
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_premium_waivers before insert on premium_waivers
for each row execute function freeze_decision_set();

create trigger iso_fund_redemptions before insert on fund_redemptions
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_fund_redemptions before insert on fund_redemptions
for each row execute function freeze_decision_set();

create trigger iso_beneficiary_findings before insert on beneficiary_findings
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_beneficiary_findings before insert on beneficiary_findings
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set_benefit_installments before insert on benefit_installments
for each row execute function freeze_decision_set();

create trigger iso_installment_survival before insert on installment_survival
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_installment_survival before insert on installment_survival
for each row execute function freeze_decision_set();

create trigger iso_installment_findings before insert on installment_findings
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_installment_findings before insert on installment_findings
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set_benefit_allocations before insert on benefit_allocations
for each row execute function freeze_decision_set();

create trigger iso_decision_losses before insert on decision_losses
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_decision_losses before insert on decision_losses
for each row execute function freeze_decision_set();

create trigger iso_liability_shares before insert on liability_shares
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_liability_shares before insert on liability_shares
for each row execute function freeze_decision_set();

create trigger iso_beneficiary_finding_evidence before insert on beneficiary_finding_evidence
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_beneficiary_finding_evidence before insert on beneficiary_finding_evidence
for each row execute function freeze_decision_set();

create trigger iso_loss_assessment_evidence before insert on loss_assessment_evidence
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_loss_assessment_evidence before insert on loss_assessment_evidence
for each row execute function freeze_decision_set();

create trigger iso_decision_evidence before insert on decision_evidence
for each row execute function require_serializable();

create trigger v5_freeze_decision_set_decision_evidence before insert on decision_evidence
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set_limit_movements before insert on limit_movements
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set_decision_recoveries before insert on decision_recoveries
for each row execute function freeze_decision_set();

create trigger v5_freeze_decision_set_decision_offsets before insert on decision_offsets
for each row execute function freeze_decision_set();

create trigger iso_claim_events before insert on claim_events
for each row execute function require_serializable();

create trigger v5_check_claim_gate_claim_events before insert on claim_events
for each row execute function check_claim_gate();

create trigger iso_review_unit_events before insert on review_unit_events
for each row execute function require_serializable();

create trigger v5_check_claim_gate_review_unit_events before insert on review_unit_events
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate_review_cases before insert on review_cases
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate_claim_decisions before insert on claim_decisions
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate_claim_calculations before insert on claim_calculations
for each row execute function check_claim_gate();

create trigger iso_coverage_assessments before insert on coverage_assessments
for each row execute function require_serializable();

create trigger v5_check_claim_gate_coverage_assessments before insert on coverage_assessments
for each row execute function check_claim_gate();

create trigger iso_claim_targets before insert on claim_targets
for each row execute function require_serializable();

create trigger v5_check_claim_gate_claim_targets before insert on claim_targets
for each row execute function check_claim_gate();

create trigger iso_claim_identities before insert on claim_identities
for each row execute function require_serializable();

create trigger v5_check_claim_gate_claim_identities before insert on claim_identities
for each row execute function check_claim_gate();

create trigger v5_check_claim_gate_claim_review_units before insert or update on claim_review_units
for each row execute function check_claim_gate();

create constraint trigger v5_check_completion_claim_events after insert on claim_events deferrable initially deferred
for each row execute function check_completion();

create constraint trigger v5_check_completion_review_unit_events after insert on review_unit_events deferrable initially deferred
for each row execute function check_completion();

create trigger iso_reserve_movements before insert on reserve_movements
for each row execute function require_serializable();

create trigger v5_gate_followup_reserve_movements before insert on reserve_movements
for each row execute function gate_followup();

create trigger v5_gate_followup_settlement_adjustments before insert on settlement_adjustments
for each row execute function gate_followup();

create trigger v5_gate_followup_payout_reversals before insert on payout_reversals
for each row execute function gate_followup();

create trigger v5_gate_followup_instruction_lines before insert on instruction_lines
for each row execute function gate_followup();

create trigger iso_item_review_units before insert or delete on item_review_units
for each row execute function require_serializable();

create trigger v5_gate_followup_item_review_units before insert or delete on item_review_units
for each row execute function gate_followup();

create trigger iso_review_unit_losses before insert or delete on review_unit_losses
for each row execute function require_serializable();

create trigger v5_gate_followup_review_unit_losses before insert or delete on review_unit_losses
for each row execute function gate_followup();

create trigger iso_coverage_effectivity before insert on coverage_effectivity
for each row execute function require_serializable();

create trigger v5_gate_followup_coverage_effectivity before insert on coverage_effectivity
for each row execute function gate_followup();

create function fixed_allocation_context() returns trigger language plpgsql as $$
begin
    if tg_table_name='recovery_sources' then
        if exists(select 1 from decision_recoveries x join decision_seals s using(decision_id)
                  where x.recovery_id=new.recovery_id) then raise exception 'Recovery sealed'; end if;
    elsif tg_table_name='collection_authorities' then
        if exists(select 1 from payment_events where instruction_id=new.instruction_id)
           or exists(select 1 from payouts where instruction_id=new.instruction_id) then
            raise exception 'Authorization too late';
        end if;
    elsif tg_table_name='claim_targets' then
        if not exists(select 1 from policy_claims c join policy_coverages g using(policy_version_ref)
            join coverage_subjects t using(coverage_id) where c.claim_id=new.claim_id
            and t.subject_id=new.subject_id) then
            raise exception 'Unknown insured target for policy';
        end if;
    end if;
    return new;
end;
$$;

create trigger freeze_sources before insert on recovery_sources
for each row execute function fixed_allocation_context();
create trigger iso_collection_authorities before insert on collection_authorities
for each row execute function require_serializable();
create trigger authorize_before_sending before insert on collection_authorities
for each row execute function fixed_allocation_context();
create trigger validate_claim_target before insert on claim_targets
for each row execute function fixed_allocation_context();

create function validate_scope() returns trigger language plpgsql as $$
declare
    e claim_review_units%rowtype;
    s limit_scopes%rowtype;
begin
    select * into strict s from limit_scopes where scope_ref=new.scope_ref;
    if not exists(select 1 from limit_programs where program_ref=new.program_ref and scope_kind=s.scope_kind) then
        raise exception 'Scope mismatch';
    end if;
    if tg_table_name='limit_accounts' then
        if exists(select 1 from limit_accounts a where a.scope_ref=s.scope_ref and a.program_ref=new.program_ref
           and daterange(a.valid_from,a.valid_until,'[)') && daterange(new.valid_from,new.valid_until,'[)')) then
            raise exception 'Overlapping account period';
        end if;
        return new;
    end if;
    select * into strict e from claim_review_units where review_unit_id=new.review_unit_id;
    if not exists(select 1 from coverage_limits c where c.coverage_id=e.coverage_id
       and c.benefit_ref=e.benefit_ref and c.program_ref=new.program_ref)
       or (s.subject_id is not null and s.subject_id<>e.subject_id)
       or (s.incident_id is not null and not exists(select 1 from review_unit_incidents x
           where x.review_unit_id=e.review_unit_id and x.incident_id=s.incident_id))
       or (s.party_id is not null and s.party_id is distinct from insured_person(e.review_unit_id))
       or exists(select 1 from claim_calculations r where r.review_unit_id=e.review_unit_id) then
        raise exception 'Wrong or late account assignment';
    end if;
    return new;
end;
$$;

create function check_run_context() returns trigger language plpgsql as $$
declare
    r claim_calculations%rowtype;
    e claim_review_units%rowtype;
    person_key uuid;
begin
    select * into strict r from claim_calculations where run_id=new.run_id;
    select * into strict e from claim_review_units where review_unit_id=r.review_unit_id;
    person_key:=insured_person(e.review_unit_id);
    if not exists(select 1 from evidence_records where evidence_id=r.snapshot_id and received_at<=r.knowledge_at)
       or exists(select 1 from run_basis_dates x join evidence_records y using(evidence_id)
                 where x.run_id=r.run_id and y.received_at>r.knowledge_at)
       or exists(select 1 from review_unit_scopes s join evidence_records z using(evidence_id)
                 where s.review_unit_id=e.review_unit_id and z.received_at>r.knowledge_at)
       or not exists(select 1 from run_incidents where run_id=r.run_id)
          and not exists(select 1 from benefit_due_events where review_unit_id=e.review_unit_id) then
        raise exception 'Missing occurrence, due event or timely snapshot';
    end if;
    if not exists(select 1 from benefit_occurrences o join evidence_records v on v.evidence_id=o.basis_id
        where o.claim_id=e.claim_id and o.coverage_id=e.coverage_id and o.benefit_ref=e.benefit_ref
          and o.subject_id=e.subject_id and o.occurrence_ref=e.occurrence_ref and v.received_at<=r.knowledge_at) then
        raise exception 'Occurrence unknown at calculation cutoff'; end if;
    if exists(select 1 from claim_identities j where j.claim_id=e.claim_id and j.reviewed_at<=r.knowledge_at)
       and not exists(select 1 from run_identities x where x.run_id=r.run_id) then
        raise exception 'Explicitly select identity findings';
    end if;
    if exists(select 1 from run_identities x join identity_reviews y using(identity_entry_id,reviewed_at)
       where x.run_id=r.run_id and (y.party_id is null or y.reviewed_at>r.knowledge_at
         or not exists(select 1 from claim_identities j where j.claim_id=e.claim_id
            and j.identity_entry_id=x.identity_entry_id and j.reviewed_at=x.reviewed_at))) then
        raise exception 'Invalid identity version';
    end if;
    if exists(select 1 from benefit_eligibility_periods p join claim_calculations earlier using(run_id)
        join claim_decisions v on v.run_id=earlier.run_id where earlier.review_unit_id=e.review_unit_id)
       and new.decision_code<>'DENIED' and not exists(select 1 from benefit_eligibility_periods p where p.run_id=r.run_id) then
        raise exception 'Restate continuing benefit periods on revision';
    end if;
    if exists(select 1 from calculation_inputs i where i.run_id=r.run_id and not exists(
         select 1 from input_evidence b where b.run_id=i.run_id and b.input_code=i.input_code and b.item_no=i.item_no)) then
        raise exception 'Missing input provenance';
    end if;
    if exists(select 1 from benefit_term_applications a where a.coverage_id=e.coverage_id and a.benefit_ref=e.benefit_ref
          and not exists(select 1 from run_terms t where t.run_id=r.run_id and t.modifier_id=a.modifier_id))
       or exists(select 1 from run_terms t where t.run_id=r.run_id and (
          not exists(select 1 from benefit_term_applications a where a.coverage_id=e.coverage_id
             and a.benefit_ref=e.benefit_ref and a.modifier_id=t.modifier_id)
          or (t.result_code='APPLIED' and coverage_status(t.modifier_id,run_day(r.run_id,'COVERAGE'),r.knowledge_at)
              is distinct from 'ACTIVE')))
       or exists(select 1 from (select modifier_id from run_terms where run_id=r.run_id and result_code='APPLIED') t
          full join (select modifier_id from rule_modifiers where rule_version_id=r.rule_version_id) m using(modifier_id)
          where t.modifier_id is null or m.modifier_id is null) then
        raise exception 'Incorrect modifier set';
    end if;
    if exists(select 1 from required_reviews q where q.rule_version_id=r.rule_version_id and
        (select x.result_code from run_reviews x where x.run_id=r.run_id and x.stage_code=q.stage_code
         order by x.step_no desc limit 1) is distinct from 'AUTHORIZED')
       or exists(select 1 from run_reviews x where x.run_id=r.run_id and x.actor_ref=r.prepared_by
          and x.result_code='AUTHORIZED') then raise exception 'Approval incomplete or self-approved'; end if;
    if new.decision_code<>'DENIED' and exists(select 1 from run_group_basis g join party_assignments j using(assignment_id)
       join group_coverage_units u on u.unit_id=j.unit_id and u.coverage_id=e.coverage_id
       where g.run_id=r.run_id and not exists(select 1 from plan_benefits b where b.plan_ref=u.plan_ref
          and b.coverage_id=e.coverage_id and b.benefit_ref=e.benefit_ref)) then raise exception 'Plan excludes item'; end if;
    if new.decision_code<>'DENIED' and coalesce(new.cash_entitlement,0)>0 and exists(select 1 from coverage_benefits z
       where z.coverage_id=e.coverage_id and z.benefit_ref=e.benefit_ref and z.expense_pool is not null)
       and not exists(select 1 from run_expenses x where x.run_id=r.run_id) then
        raise exception 'Missing expense recognition';
    end if;
    if exists(select 1 from run_expenses x where x.run_id=r.run_id) and not exists(select 1 from coverage_benefits z where z.coverage_id=e.coverage_id and z.benefit_ref=e.benefit_ref and z.expense_pool is not null) then raise exception 'Contract must define reimbursement pool'; end if;
    if exists(select 1 from run_expenses x join medical_encounters m using(encounter_id)
       join incident_parties p on p.incident_party_id=m.incident_party_id
       where x.run_id=r.run_id and (((p.party_id=insured_person(e.review_unit_id) or exists(select 1 from affected_parties h join subject_liabilities l on l.subject_id=e.subject_id where h.review_unit_id=e.review_unit_id and h.incident_party_id=p.incident_party_id))) is not true
          or not exists(select 1 from run_incidents i join incident_revisions v using(revision_id)
                         where i.run_id=x.run_id and v.incident_id=p.incident_id)
          or not exists(select 1 from item_receipt_lines l join item_review_units h using(item_id)
                         where h.review_unit_id=e.review_unit_id and l.receipt_ref=x.receipt_ref and l.line_no=x.line_no))) then
        raise exception 'Expense not attributable to request, person and incident';
    end if;
    return new;
end;
$$;

create function installment_payable(iid uuid) returns boolean language sql stable as $$
    select coalesce((select state_code from installment_events x where x.installment_id=iid
                     order by event_no desc limit 1),'RELEASED')='RELEASED'
       and (not exists(select 1 from benefit_eligibility_periods p where p.run_id=latest.run_id)
            or exists(select 1 from benefit_eligibility_periods p where p.run_id=latest.run_id
                      and p.state_code<>'SUSPENDED' and daterange(p.valid_from,p.valid_until,'[)') @> i.entitlement_on))
       and latest.decision_code<>'DENIED'
    from benefit_installments i join awarded_benefits b using(benefit_id)
    join claim_decisions d using(decision_id) join claim_calculations r using(run_id)
    cross join lateral (select x.run_id,x.decision_code from claim_calculations j join claim_decisions x using(run_id)
         where j.review_unit_id=r.review_unit_id order by x.decided_at desc limit 1) latest
    where i.installment_id=iid
$$;

create function protect_payment() returns trigger language plpgsql as $$
begin
    if tg_table_name='installment_events' then
        if new.event_no<>(select coalesce(max(event_no),0)+1 from installment_events where installment_id=new.installment_id)
          or exists(select 1 from installment_events where installment_id=new.installment_id and state_code='CANCELLED')
          or exists(select 1 from benefit_allocations a join v_allocation_balance v using(allocation_id)
                 where a.installment_id=new.installment_id and (v.principal_pending<>0
                 or (new.state_code='CANCELLED' and v.principal_open<>0))) then
            raise exception 'Resolve pending payment or balance before changing installment';
        end if;
    elsif tg_table_name='instruction_lines' then
        if not exists(select 1 from benefit_allocations a where a.allocation_id=new.allocation_id
                      and (new.interest_amount=new.reserved_amount or installment_payable(a.installment_id))) then raise exception 'Payment suspended'; end if;
    elsif tg_table_name='payouts' then
        if exists(select 1 from instruction_lines l join benefit_allocations a using(allocation_id)
                  where l.instruction_id=new.instruction_id and l.reserved_amount>l.interest_amount and installment_payable(a.installment_id) is not true)
            then raise exception 'Reconcile suspended payment before posting'; end if;
    elsif tg_table_name='settlement_adjustments' then
        if new.adjustment_code<>'REVISION' and not exists(select 1 from settlement_authorizations x
          where x.authorization_ref=new.adjustment_ref and x.allocation_id=new.allocation_id
            and x.adjustment_code=new.adjustment_code and x.amount=new.amount) then
            raise exception 'Missing exact authorized adjustment';
        end if;
    elsif tg_table_name='reserve_movements' then
        if exists(select 1 from (select sum(sum(delta_amount)) over(order by posted_on) balance
             from reserve_movements where reserve_line_id=new.reserve_line_id group by posted_on) x
             where balance<0) then raise exception 'Negative daily reserve'; end if;
    else
        if exists(select 1 from payment_instructions q join instruction_lines l using(instruction_id)
          join benefit_allocations a using(allocation_id) join benefit_installments i using(installment_id)
          join awarded_benefits b using(benefit_id) join claim_decisions d using(decision_id) join claim_calculations r using(run_id)
          join claim_review_units e using(review_unit_id) join policy_claims c using(claim_id)
          left join fx_confirmations f on f.instruction_id=q.instruction_id
          where q.instruction_id=new.instruction_id
          group by c.currency_code,q.currency_code,q.requested_amount,f.rate,f.rounding_scale
          having (c.currency_code=q.currency_code and f.rate is not null)
             or (c.currency_code<>q.currency_code and (f.rate is null
                 or round(sum(l.reserved_amount)*f.rate,f.rounding_scale)<>q.requested_amount))) then
            raise exception 'Invalid FX confirmation';
        end if;
    end if;
    return new;
end;
$$;

create function check_direction() returns trigger language plpgsql as $$
declare
    target uuid;
begin
    select review_unit_id into strict target from v_decision_delta where decision_id=new.decision_id;
    if exists(select 1 from benefit_allocations a join v_allocation_balance x using(allocation_id)
       join benefit_installments i using(installment_id) join awarded_benefits b using(benefit_id)
       join claim_decisions d using(decision_id) join claim_calculations r using(run_id)
       where r.review_unit_id=target and x.principal_pending>0 and installment_payable(i.installment_id) is not true) then
        raise exception 'Resolve pending transfers before suspending an obligation';
    end if;
    if exists(select 1 from period_rights p join benefit_obligations o using(obligation_id)
       where p.decision_id=new.decision_id and o.review_unit_id<>target)
    or exists(select 1 from awarded_benefits b join benefit_installments i using(benefit_id) join benefit_obligations o using(obligation_id)
       where b.decision_id=new.decision_id and o.review_unit_id<>target)
    or exists(select 1 from beneficiary_findings f where f.decision_id=new.decision_id
       and coalesce(f.right_amount,0)<>coalesce((select sum(p.amount) from period_rights p where p.decision_id=f.decision_id and p.beneficiary_id=f.beneficiary_id),0))
    or exists(with expected as (
       select p.beneficiary_id,p.obligation_id,sum(case when p.decision_id=new.decision_id then p.amount else -p.amount end) as qty
       from period_rights p join claim_decisions d on d.decision_id=new.decision_id
       where p.decision_id in (d.decision_id,d.prior_decision_id) group by p.beneficiary_id,p.obligation_id)
       select 1 from expected f full join (select * from v_period_postings where decision_id=new.decision_id) x using(beneficiary_id,obligation_id)
       where coalesce(f.qty,0)<>coalesce(x.booked,0) or coalesce(x.increases,0)<>greatest(coalesce(f.qty,0),0))
    or exists(select 1 from awarded_benefits nb join benefit_installments ni using(benefit_id) join benefit_allocations na using(installment_id)
       join benefit_allocations oa on oa.beneficiary_id=na.beneficiary_id join benefit_installments oi on oi.installment_id=oa.installment_id
       join v_recovery_open rs on rs.allocation_id=oa.allocation_id join claim_recoveries rr on rr.recovery_id=rs.recovery_id
       where nb.decision_id=new.decision_id and oi.obligation_id=ni.obligation_id and rr.review_unit_id=target
       and rs.uncollected>0)
    or exists(select 1 from decision_recoveries d join recovery_sources z using(recovery_id)
       join benefit_allocations a using(allocation_id) join v_allocation_balance v using(allocation_id)
       where d.decision_id=new.decision_id and (v.principal_pending>0 or v.principal_open>0))
    then raise exception 'Reconcile by beneficiary and entitlement date before collection';
    end if;
    return new;
end;
$$;

create view v_unassigned_items as
select i.submission_id,i.item_id from submission_items i
where not exists(select 1 from claim_item_assignments a where a.item_id=i.item_id);

create function verify_dispatch() returns trigger language plpgsql as $$
declare
    cid uuid;
begin
    if tg_table_name='item_review_units' then
        select claim_id into strict cid from claim_review_units where review_unit_id=new.review_unit_id;
    else
        cid:=new.claim_id;
    end if;
    if tg_table_name='benefit_occurrences' then
        if not exists(select 1 from policy_claims c join policy_coverages g using(policy_version_ref)
          join claim_targets t using(claim_id) where c.claim_id=cid and g.coverage_id=new.coverage_id
          and t.subject_id=new.subject_id) then raise exception 'Wrong occurrence scope'; end if;
    elsif tg_table_name in ('item_review_units','coverage_assessments') then
        if not exists(select 1 from claim_item_assignments where claim_id=cid and item_id=new.item_id) then
            raise exception 'Assign item before reviewing';
        end if;
    elsif tg_table_name='claim_events' then
        if new.state_code='CLOSED' and exists(select 1 from coverage_assessments z where z.claim_id=cid and z.assessed_at>new.occurred_at) then raise exception 'Close time predates assessment'; end if;
        if new.state_code='CLOSED' and exists(select 1 from claim_item_assignments a join submission_items i using(item_id)
           where a.claim_id=cid and (exists(select 1 from v_unassigned_items u where u.submission_id=i.submission_id)
             or not exists(select 1 from coverage_assessments z where z.claim_id=cid
                     and z.item_id=a.item_id and z.assessed_at between a.assigned_at and new.occurred_at))) then
            raise exception 'Unassigned sibling item or missing assessment';
        end if;
    end if;
    return new;
end;
$$;

create function verify_resolution() returns trigger language plpgsql as $$
begin
    if tg_table_name='review_outcomes' then
        if not exists(select 1 from review_evidence x join evidence_records y using(evidence_id)
                      where x.review_id=new.review_id and y.received_at<=new.closed_at)
           or exists(select 1 from review_cases c where c.review_id=new.review_id and c.review_kind='APPEAL'
              and (new.result_code not in ('UPHELD','REVISED')
               or (new.result_code='REVISED')<>(new.replacement_id is not null)
               or (new.replacement_id is not null and not exists(select 1 from review_decisions x
                  join claim_decisions d on d.prior_decision_id=x.decision_id join decision_seals s on s.decision_id=d.decision_id
                  where x.review_id=c.review_id and d.decision_id=new.replacement_id
                  and d.decided_at>=c.opened_at and s.sealed_at<=new.closed_at)))) then
            raise exception 'Incomplete appeal outcome or supporting evidence';
        end if;
    elsif tg_table_name in ('review_evidence','review_decisions') then
        if exists(select 1 from review_outcomes where review_id=new.review_id) then raise exception 'Review sealed'; end if;
    else
        if new.state_code='CLOSED' and exists(select 1 from claim_calculations r join claim_decisions d using(run_id)
             where r.review_unit_id=new.review_unit_id and (
             not exists(select 1 from decision_notices n join evidence_records z using(evidence_id)
                         where n.decision_id=d.decision_id and z.received_at between d.decided_at and new.occurred_at)
             or exists(select 1 from awarded_benefits b join premium_waivers w using(benefit_id)
                where b.decision_id=d.decision_id and not exists(select 1 from waiver_events v
                where v.benefit_id=w.benefit_id and v.premium_ref=w.premium_ref and v.starts_on=w.starts_on)))) then
            raise exception 'Missing notification or waiver implementation';
        end if;
    end if;
    return new;
end;
$$;

create trigger iso_run_basis_dates before insert on run_basis_dates
for each row execute function require_serializable();

create trigger v6_guard_run_run_basis_dates before insert on run_basis_dates
for each row execute function guard_run();

create trigger iso_run_terms before insert on run_terms
for each row execute function require_serializable();

create trigger v6_guard_run_run_terms before insert on run_terms
for each row execute function guard_run();

create trigger iso_run_identities before insert on run_identities
for each row execute function require_serializable();

create trigger v6_guard_run_run_identities before insert on run_identities
for each row execute function guard_run();

create trigger iso_input_evidence before insert on input_evidence
for each row execute function require_serializable();

create trigger v6_guard_run_input_evidence before insert on input_evidence
for each row execute function guard_run();

create trigger v6_freeze_basis_run_basis_dates before insert on run_basis_dates
for each row execute function freeze_basis();

create trigger iso_benefit_due_events before insert or update on benefit_due_events
for each row execute function require_serializable();

create trigger v6_freeze_basis_benefit_due_events before insert or update on benefit_due_events
for each row execute function freeze_basis();

create trigger iso_member_eligibility before insert or update on member_eligibility
for each row execute function require_serializable();

create trigger v6_freeze_basis_member_eligibility before insert or update on member_eligibility
for each row execute function freeze_basis();

create trigger iso_benefit_occurrences before insert on benefit_occurrences
for each row execute function require_serializable();

create trigger v6_check_claim_gate_benefit_occurrences before insert on benefit_occurrences
for each row execute function check_claim_gate();

create trigger iso_claim_item_assignments before insert on claim_item_assignments
for each row execute function require_serializable();

create trigger v6_check_claim_gate_claim_item_assignments before insert on claim_item_assignments
for each row execute function check_claim_gate();

create trigger v6_verify_dispatch_benefit_occurrences before insert on benefit_occurrences
for each row execute function verify_dispatch();

create trigger v6_verify_dispatch_item_review_units before insert on item_review_units
for each row execute function verify_dispatch();

create trigger v6_verify_dispatch_coverage_assessments before insert on coverage_assessments
for each row execute function verify_dispatch();

create trigger v6_verify_dispatch_claim_events before insert on claim_events
for each row execute function verify_dispatch();

create constraint trigger v6_verify_resolution_review_outcomes after insert on review_outcomes deferrable initially deferred
for each row execute function verify_resolution();

create constraint trigger v6_verify_resolution_review_unit_events after insert on review_unit_events deferrable initially deferred
for each row execute function verify_resolution();

create trigger iso_review_evidence before insert on review_evidence
for each row execute function require_serializable();

create trigger v6_verify_resolution_review_evidence before insert on review_evidence
for each row execute function verify_resolution();

create trigger v6_verify_resolution_review_decisions before insert on review_decisions
for each row execute function verify_resolution();

create trigger v6_check_run_context_claim_decisions before insert on claim_decisions
for each row execute function check_run_context();

create trigger iso_limit_accounts before insert on limit_accounts
for each row execute function require_serializable();

create trigger v6_validate_scope_limit_accounts before insert on limit_accounts
for each row execute function validate_scope();

create trigger iso_review_unit_scopes before insert on review_unit_scopes
for each row execute function require_serializable();

create trigger v6_validate_scope_review_unit_scopes before insert on review_unit_scopes
for each row execute function validate_scope();

create trigger iso_installment_events before insert on installment_events
for each row execute function require_serializable();

create trigger v6_protect_payment_installment_events before insert on installment_events
for each row execute function protect_payment();

create constraint trigger v6_protect_payment_settlement_adjustments after insert on settlement_adjustments deferrable initially deferred
for each row execute function protect_payment();

create constraint trigger v6_protect_payment_instruction_lines after insert on instruction_lines deferrable initially deferred
for each row execute function protect_payment();

create constraint trigger v6_protect_payment_payouts after insert on payouts deferrable initially deferred
for each row execute function protect_payment();

create constraint trigger v6_protect_payment_payment_instructions after insert on payment_instructions deferrable initially deferred
for each row execute function protect_payment();

create trigger iso_fx_confirmations before insert on fx_confirmations
for each row execute function require_serializable();

create constraint trigger v6_protect_payment_fx_confirmations after insert on fx_confirmations deferrable initially deferred
for each row execute function protect_payment();

create constraint trigger v6_protect_payment_reserve_movements after insert on reserve_movements deferrable initially deferred
for each row execute function protect_payment();

create trigger v6_check_direction_decision_seals before insert on decision_seals
for each row execute function check_direction();

create trigger iso_decision_notices before insert on decision_notices
for each row execute function require_serializable();

create trigger iso_waiver_events before insert on waiver_events
for each row execute function require_serializable();

create trigger iso_settlement_authorizations before insert on settlement_authorizations
for each row execute function require_serializable();

create trigger write_benefit_occurrences before update or delete on benefit_occurrences
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_limit_programs before update or delete on limit_programs
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_limit_scopes before update or delete on limit_scopes
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_review_unit_scopes before update or delete on review_unit_scopes
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_item_assignments before update or delete on claim_item_assignments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_claim_links before update or delete on claim_links
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_run_basis_dates before update or delete on run_basis_dates
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_run_terms before update or delete on run_terms
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_rule_modifiers before update or delete on rule_modifiers
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_input_evidence before update or delete on input_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_run_identities before update or delete on run_identities
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_required_reviews before update or delete on required_reviews
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_plan_benefits before update or delete on plan_benefits
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_review_evidence before update or delete on review_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_notices before update or delete on decision_notices
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_installment_events before update or delete on installment_events
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_waiver_events before update or delete on waiver_events
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_settlement_authorizations before update or delete on settlement_authorizations
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_fx_confirmations before update or delete on fx_confirmations
for each row execute function enforce_row_write_mode('APPEND');

create function preserve_ledger_basis() returns trigger language plpgsql as $$
begin
    if tg_table_name='review_unit_incidents' then
        if exists(select 1 from review_unit_scopes x join limit_scopes s using(scope_ref)
            where x.review_unit_id=old.review_unit_id and s.incident_id=old.incident_id)
          then raise exception 'Incident owns an assigned limit'; end if;
        return old;
    elsif tg_table_name='coverage_assessments' then
        if new.assessed_at<(select assigned_at from claim_item_assignments where
            item_id=new.item_id and claim_id=new.claim_id) then raise exception 'Assessment before assignment'; end if;
        if new.result_code='TRANSFERRED' and not exists(select 1 from claim_links k
             join claim_item_assignments a on a.claim_id=k.related_id
             where k.claim_id=new.claim_id and a.item_id=new.item_id)
             then raise exception 'Missing receiving assignment'; end if;
    elsif tg_table_name='claim_links' then
        if exists(with recursive related(id) as (
            select new.related_id union select k.related_id from claim_links k join related p on k.claim_id=p.id
        ) select 1 from related where id=new.claim_id) then raise exception 'Case transfer cycle'; end if;
    elsif tg_table_name='installment_events' then
        if exists(select 1 from installment_events where installment_id=new.installment_id
             and event_no=new.event_no-1 and state_code=new.state_code)
           or (new.event_no=1 and new.state_code='RELEASED') then raise exception 'Invalid payment hold change'; end if;
    elsif tg_table_name='benefit_eligibility_periods' then
        if new.state_code='SUSPENDED' and exists(select 1 from claim_calculations r join claim_calculations earlier
            on earlier.review_unit_id=r.review_unit_id join claim_decisions d on d.run_id=earlier.run_id
            join awarded_benefits b using(decision_id) join benefit_installments i using(benefit_id)
            join benefit_allocations a using(installment_id) join v_allocation_balance v using(allocation_id)
            where r.run_id=new.run_id and v.principal_pending>0
             and daterange(new.valid_from,new.valid_until,'[)') @> i.entitlement_on) then
            raise exception 'Resolve pending bank transactions before suspension';
        end if;
    end if;
    return new;
end;
$$;

create trigger iso_claim_links before insert on claim_links
for each row execute function require_serializable();
create trigger enforce_case_link before insert on claim_links
for each row execute function preserve_ledger_basis();
create trigger protect_scope_incident before delete on review_unit_incidents
for each row execute function preserve_ledger_basis();
create trigger validate_assignment before insert on coverage_assessments
for each row execute function preserve_ledger_basis();
create trigger validate_hold before insert on installment_events
for each row execute function preserve_ledger_basis();
create trigger validate_suspension before insert on benefit_eligibility_periods
for each row execute function preserve_ledger_basis();

create function validate_history8() returns trigger language plpgsql as $$
begin
 if tg_table_name='assessment_relations' then
  if exists(select 1 from run_assessments where determination_id=new.replacement_id)
    or not exists(select 1 from v_assessments a join v_assessments b using(assessment_case_id)
      where a.determination_id=new.previous_id and b.determination_id=new.replacement_id and b.assessed_at>a.assessed_at
      and (new.relation_type not in ('PROGRESSION','CONFIRMATION','REASSESSMENT') or b.effective_on>=a.effective_on)
      and (new.relation_type<>'CONFIRMATION' or b.result_code=a.result_code)
      and (new.relation_type='REVOCATION')=(b.result_code='REVOKED'))
  then raise exception 'Invalid or frozen assessment relation'; end if;
 elsif tg_table_name='diagnosis_sources' then
  if exists(select 1 from assessment_diagnoses where fact_version_id=new.fact_version_id)
   or exists(select 1 from evidence_records f join diagnosis_versions v on v.fact_version_id=new.fact_version_id
        where f.evidence_id=new.evidence_id and f.received_at>v.recorded_at)
  then raise exception 'Frozen or premature source'; end if;
 elsif tg_table_name='diagnosis_versions' then
  if exists(select 1 from diagnosis_versions where fact_ref=new.fact_ref and
     (recorded_at>=new.recorded_at or incident_party_id<>new.incident_party_id))
  then raise exception 'Append fact versions in order'; end if;
 elsif tg_table_name='decision_exceptions' then
  if exists(select 1 from claim_decisions where run_id=new.run_id) then raise exception 'Already decided'; end if;
 elsif tg_table_name='document_requirements' then
  if exists(select 1 from completeness_assessments c where c.review_unit_id=new.review_unit_id and c.assessed_at>=new.requested_at)
  then raise exception 'Backdated document request'; end if;
 elsif tg_table_name='requirement_assessments' then
  if not exists(select 1 from document_requirements d where d.requirement_id=new.requirement_id and d.requested_at<=new.assessed_at
   and not exists(select 1 from completeness_assessments c where c.review_unit_id=d.review_unit_id and c.assessed_at>=new.assessed_at))
  then raise exception 'Document determination outside open window'; end if;
 elsif tg_table_name='requirement_evidence' then
  if not exists(select 1 from requirement_assessments f join document_requirements d using(requirement_id)
   join evidence_records s on s.evidence_id=new.evidence_id where f.finding_id=new.finding_id and s.received_at<=f.assessed_at
   and not exists(select 1 from completeness_assessments c where c.review_unit_id=d.review_unit_id and c.assessed_at>=f.assessed_at))
  then raise exception 'Invalid document evidence time'; end if;
 elsif tg_table_name='completeness_assessments' then
  if exists(select 1 from completeness_assessments where review_unit_id=new.review_unit_id and assessed_at>=new.assessed_at)
   or (new.complete_on is not null and exists(select 1 from document_requirements d
   left join lateral (select * from requirement_assessments x where x.requirement_id=d.requirement_id and x.assessed_at<=new.assessed_at
     order by x.assessed_at desc limit 1) h on true
   where d.review_unit_id=new.review_unit_id and d.requested_at<=new.assessed_at and
    (coalesce(h.result_code,'MISSING')='MISSING' or not exists(select 1 from requirement_evidence z where z.finding_id=h.finding_id))))
  then raise exception 'Unresolved requirement or stale completeness'; end if;
 elsif tg_table_name='claim_deadlines' then
  if not exists(select 1 from completeness_assessments c join claim_review_units e using(review_unit_id)
    join benefit_deadline_rules b using(coverage_id,benefit_ref)
    where c.completeness_id=new.completeness_id and c.assessed_at<=new.assessed_at and b.rule_ref=new.rule_ref
      and (new.purpose='REVIEW' or c.complete_on is not null))
  then raise exception 'Invalid deadline basis'; end if;
 elsif tg_table_name='candidate_results' then
  if not exists(select 1 from review_candidates c join evidence_records z using(evidence_id)
      where c.claim_id=new.claim_id and c.coverage_id=new.coverage_id and c.benefit_ref=new.benefit_ref
      and c.procedure_id=new.procedure_id and z.received_at<=new.reviewed_at)
   or exists(select 1 from candidate_results c where c.claim_id=new.claim_id and c.coverage_id=new.coverage_id
     and c.benefit_ref=new.benefit_ref and c.procedure_id=new.procedure_id and c.reviewed_at>=new.reviewed_at)
  then raise exception 'Append candidate result in order'; end if;
 end if;
 return new;
end;
$$;

create function check_cash8() returns trigger language plpgsql as $$
declare
 rid uuid;
begin
 if tg_table_name='interest_returns' then
   if not exists(select 1 from v_allocation_balance a where a.allocation_id=new.allocation_id
     and a.net_interest_paid>=a.interest_due and a.interest_available>=0)
   then raise exception 'Excess interest refund'; end if;
   return null;
 end if;
 select recovery_id into strict rid from recovery_receipts where receipt_key=new.receipt_key;
 if exists(select 1 from recovery_sources where recovery_id=rid) or tg_table_name='recovery_applications' then
   if (select sum(amount) from recovery_applications where receipt_key=new.receipt_key) is distinct from
      (select amount from recovery_receipts where receipt_key=new.receipt_key)
     or exists(select 1 from recovery_applications h left join v_recovery_open s
       on s.recovery_id=rid and s.allocation_id=h.allocation_id and s.payment_ref=h.payment_ref
       where h.receipt_key=new.receipt_key and (s.recovery_id is null or s.uncollected<0))
   then raise exception 'Invalid recovery distribution'; end if;
 end if;
 return null;
end;
$$;
create trigger append8 before update or delete on benefit_obligations for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on benefit_obligations for each row execute function require_serializable();
create trigger append8 before update or delete on diagnosis_versions for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on diagnosis_versions for each row execute function require_serializable();
create trigger append8 before update or delete on diagnosis_sources for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on diagnosis_sources for each row execute function require_serializable();
create trigger append8 before update or delete on assessment_relations for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on assessment_relations for each row execute function require_serializable();
create trigger append8 before update or delete on rule_conclusions for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on rule_conclusions for each row execute function require_serializable();
create trigger append8 before update or delete on decision_exceptions for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on decision_exceptions for each row execute function require_serializable();
create trigger append8 before update or delete on document_requirements for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on document_requirements for each row execute function require_serializable();
create trigger append8 before update or delete on requirement_assessments for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on requirement_assessments for each row execute function require_serializable();
create trigger append8 before update or delete on requirement_evidence for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on requirement_evidence for each row execute function require_serializable();
create trigger append8 before update or delete on completeness_assessments for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on completeness_assessments for each row execute function require_serializable();
create trigger append8 before update or delete on interest_returns for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on interest_returns for each row execute function require_serializable();
create trigger append8 before update or delete on recovery_applications for each row execute function enforce_row_write_mode('APPEND');
create trigger iso8 before insert on recovery_applications for each row execute function require_serializable();
create trigger validate8 before insert on candidate_results for each row execute function validate_history8();
create trigger validate8 before insert on claim_deadlines for each row execute function validate_history8();
create trigger validate8 before insert on assessment_relations for each row execute function validate_history8();
create trigger validate8 before insert on diagnosis_versions for each row execute function validate_history8();
create trigger validate8 before insert on diagnosis_sources for each row execute function validate_history8();
create trigger validate8 before insert on decision_exceptions for each row execute function validate_history8();
create trigger validate8 before insert on document_requirements for each row execute function validate_history8();
create trigger validate8 before insert on requirement_assessments for each row execute function validate_history8();
create trigger validate8 before insert on requirement_evidence for each row execute function validate_history8();
create trigger validate8 before insert on completeness_assessments for each row execute function validate_history8();
create constraint trigger cash8 after insert on recovery_receipts deferrable initially deferred for each row execute function check_cash8();
create constraint trigger cash8 after insert on recovery_applications deferrable initially deferred for each row execute function check_cash8();
create constraint trigger cash8 after insert on interest_returns deferrable initially deferred for each row execute function check_cash8();

create function guard11() returns trigger language plpgsql as $$
begin
 if tg_table_name='assessment_cases' then
  if not exists(select 1 from claim_review_units u join benefit_criteria b using(coverage_id,benefit_ref)
      where u.review_unit_id=new.review_unit_id and b.criterion_ref=new.criterion_ref)
  then raise exception 'Criterion outside benefit'; end if;
 elsif tg_table_name='benefit_eligibility_assessments' then
  if not exists(select 1 from assessment_cases c join criterion_outcomes o using(criterion_ref)
       where c.assessment_case_id=new.assessment_case_id and o.result_code=new.result_code)
  then raise exception 'Unknown criterion outcome'; end if;
 elsif tg_table_name='calculation_prior_awards' then
  if exists(select 1 from claim_decisions where run_id=new.run_id)
  then raise exception 'Decided run'; end if;
 else
  if exists(select 1 from claim_calculations r join claim_review_units u using(review_unit_id)
    where (u.coverage_id,u.benefit_ref,r.rule_version_id)=(new.coverage_id,new.benefit_ref,new.rule_version_id))
  then raise exception 'Used coordination rule'; end if;
  if tg_table_name='benefit_dependencies' then
   if not exists(select 1 from policy_coverages a join policy_coverages b using(policy_version_ref)
     where a.coverage_id=new.coverage_id and b.coverage_id=new.source_coverage_id)
   then raise exception 'Different policy versions'; end if;
  end if;
 end if;
 return new;
end;
$$;

create view v_prior_awards as
select r.run_id,d.decision_id as source_decision_id,d.cash_entitlement,
       pc.currency_code=sc.currency_code as same_currency
from claim_calculations r join claim_review_units u using(review_unit_id)
join policy_claims pc on pc.claim_id=u.claim_id
join benefit_dependencies b on (b.coverage_id,b.benefit_ref,b.rule_version_id)=(u.coverage_id,u.benefit_ref,r.rule_version_id)
join claim_review_units s on (s.coverage_id,s.benefit_ref,s.subject_id,s.occurrence_ref)=
 (b.source_coverage_id,b.source_benefit_ref,u.subject_id,u.occurrence_ref)
join policy_claims sc on sc.claim_id=s.claim_id
join claim_calculations z on z.review_unit_id=s.review_unit_id
join claim_decisions d on d.run_id=z.run_id
join decision_seals f on f.decision_id=d.decision_id
where f.sealed_at<=r.knowledge_at and d.cash_entitlement>0
and not exists(select 1 from claim_decisions n join decision_seals h using(decision_id)
 where n.prior_decision_id=d.decision_id and h.sealed_at<=r.knowledge_at);

create function coordinate11() returns trigger language plpgsql as $$
declare
 m text;
 gross numeric;
 prior_total numeric;
 n integer;
begin
 select c.mode_code into m from claim_calculations r join claim_review_units u using(review_unit_id)
 join benefit_coordination_rules c using(coverage_id,benefit_ref,rule_version_id)
 where r.run_id=new.run_id;
 if m is not null and not exists(select 1 from claim_calculations r join claim_review_units u using(review_unit_id)
 join benefit_dependencies b using(coverage_id,benefit_ref,rule_version_id) where r.run_id=new.run_id)
 then raise exception 'Missing source benefit'; end if;
 if exists(select 1 from (select * from v_prior_awards where run_id=new.run_id) v
 full join (select * from calculation_prior_awards where run_id=new.run_id) a using(run_id,source_decision_id)
 left join calculation_items i on i.run_id=a.run_id and i.line_no=a.line_no
 where v.same_currency is not true or a.run_id is null
 or (a.line_no is not null and (i.component_code<>'PRIOR_AWARD' or i.amount>=0 or -i.amount>v.cash_entitlement)))
 or exists(select 1 from calculation_items i where i.run_id=new.run_id and i.component_code='PRIOR_AWARD'
 and not exists(select 1 from calculation_prior_awards a where a.run_id=i.run_id and a.line_no=i.line_no))
 then raise exception 'Missing, foreign or invalid prior award'; end if;
 select count(*),sum(cash_entitlement) into n,prior_total from v_prior_awards where run_id=new.run_id;
 if n=0 then return new; end if;
 if m in ('EXCLUSIVE','TERMINATED') then
  if new.decision_code<>'DENIED' or exists(select 1 from calculation_prior_awards where run_id=new.run_id and line_no is not null)
  then raise exception 'Prior award precludes benefit'; end if;
 else
  select coalesce(t.suggested_amount,0)-coalesce((select sum(amount) from calculation_items
    where run_id=new.run_id and component_code='PRIOR_AWARD'),0) into gross
  from v_calculation_totals t where t.run_id=new.run_id;
  if (m='HIGHEST' and n>1) or gross<0 or coalesce(new.cash_entitlement,0)<>greatest(0,gross-prior_total)
    or (select coalesce(sum(-amount),0) from calculation_items where run_id=new.run_id and component_code='PRIOR_AWARD')<>least(gross,prior_total)
  then raise exception 'Incorrect coordinated entitlement'; end if;
 end if;
 return new;
end;
$$;
create trigger coordinate11 before insert on claim_decisions for each row execute function coordinate11();
create trigger write11 before update or delete on assessment_cases for each row execute function enforce_row_write_mode('APPEND');
create trigger iso11 before insert on assessment_cases for each row execute function require_serializable();
create trigger guard11 before insert on assessment_cases for each row execute function guard11();
create trigger write11 before update or delete on benefit_coordination_rules for each row execute function enforce_row_write_mode('APPEND');
create trigger iso11 before insert on benefit_coordination_rules for each row execute function require_serializable();
create trigger guard11 before insert on benefit_coordination_rules for each row execute function guard11();
create trigger write11 before update or delete on benefit_dependencies for each row execute function enforce_row_write_mode('APPEND');
create trigger iso11 before insert on benefit_dependencies for each row execute function require_serializable();
create trigger guard11 before insert on benefit_dependencies for each row execute function guard11();
create trigger write11 before update or delete on calculation_prior_awards for each row execute function enforce_row_write_mode('APPEND');
create trigger iso11 before insert on calculation_prior_awards for each row execute function require_serializable();
create trigger guard11 before insert on calculation_prior_awards for each row execute function guard11();
create trigger guard11 before insert on benefit_eligibility_assessments for each row execute function guard11();
```
