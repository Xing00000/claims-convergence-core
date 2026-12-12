# 壽險理賠資料模型精簡版 v0.0.1

PostgreSQL 16 · 53 張表 · 195 個欄位 · 38 個明建索引 · 1 個收據檢視表

[給付流程](#flow) · [關係圖](#erd) · [逐欄字典](#dictionary) · [正規化](#normal) · [驗收案例](#cases) · [完整建置 DDL](#ddl)

本版適用個人壽險、已確認成員資格的團體壽險及人身保險附約。相較[通用版](./insurance_claims_v0_0_1.md)，省去財物標的、責任分攤、查勘定損及跨險種標的子型。兩份文件各自包含建表定義，請擇一在空白 schema 建置。同名表的欄位及鍵可能不同，不能直接疊加。

<a id="flow"></a>

## 1. 從申請到履行

**先辨識保障承保誰。** 每一保單版本可有多項保障。每項保障透過 `coverage_subjects(coverage_id, party_id)` 連到一位或多位自然人。團體要保人、受益人、代理人與實際收款人仍可為組織。核定時要區分申請人提出的要求、保單實際給付責任與最終領款人。

|給付情境|需要記錄的事實|核定後如何履行|
|---|---|---|
|一般身故、宣告死亡|事件記死亡日，查證另記所採基準日與查核時間，連到死亡證明、通報或法院文件|逐人認定受益權，核定一期或多期本金|
|意外身故|受傷和死亡分開登錄並連結前後事件。每一原因可有不同契約認定|一般與意外給付分子案。傷害、身故均無須住院列|
|失能、失能加重、長照|逐項登錄失能等級、工作能力或照護資格的查證結果。複查新增結果|核定引用本次及既往依據，續付按期核對資格|
|滿期、生存金、年金|直接從保單案件建立子案與契約到期基準，按條款查核生存|一次金只建一期。年金按已排定期次記錄，保證期後按需要複查|
|保費豁免|核定連到適用的疾病或失能查證|逐項記免繳期間，不建立零元支付|
|重大疾病、住院、手術、實支實付|按需要記確診、住院、病房、處置、量表與收據費用行|僅選取本項申請涵蓋的就醫事實，避免同張收據全額重複給付|
|投資型壽險|逐筆記錄已成交的基金贖回及評價日|依契約另行核定給付，不能直接把贖回淨額當作保險金|

### 業務規則與假設

- **BR-01　主體。** 自然人和組織共用主體鍵。證件制度涵蓋種類、法域及核發者。不同主體可持有相同號碼。自然人同號須比對生日和性別，兩者全符也只作候選。缺漏、衝突或多候選交人工覆核。組織查登記證明。核身服務保存歸戶候選與歷次決議，本版只接收已確認主體。
- **BR-02　收件。** 一份送件可含多個申請項目，允許同類重複。一個事件限一名被保險人，分類與成因均可多筆。多人同時受傷時按人建立事件。跨人共同事故調查使用通用版。
- **BR-03　查證。** 每次查證限一人、一項版本化判準和一個基準日，可引用多份憑據及多個同人事件。查核結果按判準定義解讀，文件種類不能代替查證結論。
- **BR-04　醫療。** 同一事件可分次入院。病房按時間段記錄，只有日期時不捏造轉房時間。量表版本在量表內識別，指標在版本內識別。每次評估同一指標只記一個實測值。
- **BR-05　契約。** 版內保障項次唯一。一個案件採一個承保版本，核賠幣別按個案選定。子案指定一個保障及被保險人，可由多項申請合併，或由契約到期直接啟動。改判另新增一筆核定，同子案核定時間不得重複。
- **BR-06　依據。** 同一核定可採用多項原因與查證。失能加重可同時引用 PRIOR 與 CURRENT。免繳期間含首日、不含復繳日。投資贖回成交鍵不重複。
- **BR-07　給付。** 一次裁定對每位權利人有一筆資格結論，每期每位權利人有一筆分配。每筆支付限一位實收人，可合併或分次沖銷。加減款明細鍵只在該分配下唯一。
- **BR-08　憑據。** 來源、外部紀錄鍵及原件版次共同識別一份文件或通報。來源管道與出具者可不同。收件、確診、查證、受益資格及裁定各自關聯所用原件。更正件另建版本。

### 系統邊界

團體成員及眷屬條件須先由承保端按基準日驗證，確認後建立保障與被保險人配對。未具名群體、完整身分申報與歸戶歷程請參考通用版。商品規則、費率、等待期、稅費及遲延利息計算、文件原件、銀行指令與帳務沖正由來源系統保存。這些外部資料須能按版本回查。

<a id="erd"></a>

## 2. 關係圖

跨圖同名表是同一實體。圖中基數以資料庫約束為準。實線表示外鍵納入子表主鍵，複合鍵組合請見欄位字典。

### 1　主體與核身

```mermaid
erDiagram
  direction TB
  parties {
    uuid party_id PK
    text party_kind
    text display_name
    bigint lock_version
  }
  persons {
    uuid party_id PK, FK
    date birth_date
    text gender_code
    bigint lock_version
  }
  party_identifiers {
    uuid party_id PK, FK
    text identifier_scheme PK
    text identifier_value PK
  }
  parties ||--o| persons : party_id
  parties ||--o{ party_identifiers : party_id
```

### 2　申請與事故

```mermaid
erDiagram
  direction TB
  claim_submissions {
    uuid submission_id PK
    timestamptz received_at
    bigint lock_version
  }
  submission_items {
    uuid item_id PK
    uuid submission_id FK
    text benefit_code
    bigint lock_version
  }
  item_parties {
    uuid item_id PK, FK
    uuid party_id PK, FK
    text role_code PK
  }
  incidents {
    uuid incident_id PK
    uuid party_id FK
    date occurred_on
    bigint lock_version
  }
  incident_categories {
    uuid incident_id PK, FK
    text category_code PK
  }
  incident_causes {
    uuid incident_id PK, FK
    text cause_code PK
  }
  item_incidents {
    uuid item_id PK, FK
    uuid incident_id PK, FK
  }
  claim_submissions ||..o{ submission_items : submission_id
  submission_items ||--o{ item_parties : item_id
  parties ||--o{ item_parties : party_id
  persons ||..o{ incidents : party_id
  incidents ||--o{ incident_categories : incident_id
  incidents ||--o{ incident_causes : incident_id
  submission_items ||--o{ item_incidents : item_id
  incidents ||--o{ item_incidents : incident_id
```

### 3　身故、失能、長照與生存

```mermaid
erDiagram
  direction TB
  incident_links {
    uuid prior_id PK, FK
    uuid subsequent_id PK, FK
  }
  benefit_checks {
    uuid check_id PK
    uuid party_id FK
    text criterion_ref
    date as_of_date
    text result_code
    timestamptz checked_at
  }
  check_incidents {
    uuid check_id PK, FK
    uuid incident_id PK, FK
  }
  check_evidence {
    uuid check_id PK, FK
    uuid evidence_id PK, FK
  }
  incidents ||--o{ incident_links : prior_id
  incidents ||--o{ incident_links : subsequent_id
  persons ||..o{ benefit_checks : party_id
  benefit_checks ||--o{ check_incidents : check_id
  incidents ||--o{ check_incidents : incident_id
  benefit_checks ||--o{ check_evidence : check_id
  evidence_records ||--o{ check_evidence : evidence_id
```

### 4　醫療與臨床證據

```mermaid
erDiagram
  direction TB
  inpatient_stays {
    uuid stay_id PK
    uuid incident_id FK
    text facility_ref
    date admitted_on
    date discharged_on
    bigint lock_version
  }
  ward_segments {
    uuid stay_id PK, FK
    timestamptz started_at PK
    timestamptz ended_at
    text ward_code
    bigint lock_version
  }
  item_stays {
    uuid item_id PK, FK
    uuid stay_id PK, FK
  }
  diagnoses {
    uuid incident_id PK, FK
    text diagnosis_code PK
    date confirmed_on PK
  }
  procedures {
    uuid procedure_id PK
    uuid incident_id FK
    text procedure_code
    date performed_on
    bigint lock_version
  }
  assessments {
    uuid assessment_id PK
    uuid incident_id FK
    date assessed_on
    bigint lock_version
  }
  assessment_metrics {
    text instrument_code PK
    text version_code PK
    text metric_code PK
  }
  assessment_results {
    uuid assessment_id PK, FK
    text instrument_code PK, FK
    text version_code PK, FK
    text metric_code PK, FK
    numeric measured_value
    bigint lock_version
  }
  medical_receipts {
    text receipt_ref PK
    uuid incident_id FK
    text currency_code
    bigint lock_version
  }
  receipt_lines {
    text receipt_ref PK, FK
    integer line_no PK
    uuid stay_id FK
    text unlinked_care_code
    text expense_code
    numeric self_paid
    bigint lock_version
  }
  item_receipt_lines {
    uuid item_id PK, FK
    text receipt_ref PK, FK
    integer line_no PK, FK
  }
  incidents ||..o{ inpatient_stays : incident_id
  inpatient_stays ||--o{ ward_segments : stay_id
  submission_items ||--o{ item_stays : item_id
  inpatient_stays ||--o{ item_stays : stay_id
  incidents ||--o{ diagnoses : incident_id
  incidents ||..o{ procedures : incident_id
  incidents ||..o{ assessments : incident_id
  assessments ||--o{ assessment_results : assessment_id
  assessment_metrics ||--o{ assessment_results : instrument_code_version_code_metric_code
  incidents ||..o{ medical_receipts : incident_id
  medical_receipts ||--o{ receipt_lines : receipt_ref
  inpatient_stays |o..o{ receipt_lines : stay_id
  submission_items ||--o{ item_receipt_lines : item_id
  receipt_lines ||--o{ item_receipt_lines : receipt_ref_line_no
```

### 5　保單、承保對象與核定

```mermaid
erDiagram
  direction TB
  policy_versions {
    text policy_version_ref PK
    text policy_ref UK
    text version_code UK
  }
  policy_coverages {
    uuid coverage_id PK
    text policy_version_ref FK, UK
    text coverage_ref UK
  }
  coverage_subjects {
    uuid coverage_id PK, FK
    uuid party_id PK, FK
  }
  policy_roles {
    text policy_version_ref PK, FK
    uuid party_id PK, FK
    text role_code PK
  }
  policy_claims {
    uuid claim_id PK
    text policy_version_ref FK
    text currency_code
    bigint lock_version
  }
  subclaims {
    uuid subclaim_id PK
    uuid claim_id FK
    uuid coverage_id FK
    uuid party_id FK
    text benefit_code
    bigint lock_version
  }
  item_subclaims {
    uuid item_id PK, FK
    uuid subclaim_id PK, FK
  }
  benefit_due_events {
    uuid subclaim_id PK, FK
    date due_on
    bigint lock_version
  }
  decisions {
    uuid decision_id PK
    uuid subclaim_id FK, UK
    timestamptz decided_at UK
    text decision_code
    text reason
    text reviewer_ref
  }
  reserve_movements {
    text posting_ref PK
    uuid subclaim_id FK
    date posted_on
    numeric delta_amount
  }
  policy_versions ||..o{ policy_coverages : policy_version_ref
  policy_coverages ||--o{ coverage_subjects : coverage_id
  persons ||--o{ coverage_subjects : party_id
  policy_versions ||--o{ policy_roles : policy_version_ref
  parties ||--o{ policy_roles : party_id
  policy_versions ||..o{ policy_claims : policy_version_ref
  policy_claims ||..o{ subclaims : claim_id
  coverage_subjects ||..o{ subclaims : coverage_id_party_id
  submission_items ||--o{ item_subclaims : item_id
  subclaims ||--o{ item_subclaims : subclaim_id
  subclaims ||--o| benefit_due_events : subclaim_id
  subclaims ||..o{ decisions : subclaim_id
  subclaims ||..o{ reserve_movements : subclaim_id
```

### 6　各項核定依據、豁免與投資給付

```mermaid
erDiagram
  direction TB
  decision_causes {
    uuid decision_id PK, FK
    uuid incident_id PK, FK
    text cause_code PK, FK
    text finding_code
  }
  decision_checks {
    uuid decision_id PK, FK
    uuid check_id PK, FK
    text basis_role
  }
  premium_waivers {
    uuid decision_id PK, FK
    text premium_ref PK
    date starts_on PK
    date ends_before
  }
  fund_redemptions {
    text trade_ref PK
    uuid decision_id FK
    text fund_ref
    date valuation_on
    numeric units
    numeric proceeds
  }
  decisions ||--o{ decision_causes : decision_id
  incident_causes ||--o{ decision_causes : incident_id_cause_code
  decisions ||--o{ decision_checks : decision_id
  benefit_checks ||--o{ decision_checks : check_id
  decisions ||--o{ premium_waivers : decision_id
  decisions ||..o{ fund_redemptions : decision_id
```

### 7　受益權、各期給付與支付

```mermaid
erDiagram
  direction TB
  beneficiary_findings {
    uuid decision_id PK, FK
    uuid beneficiary_id PK, FK
    text basis_code
    text result_code
  }
  benefit_installments {
    uuid installment_id PK
    uuid decision_id FK, UK
    integer installment_no UK
    date due_on
    numeric approved_amount
  }
  installment_checks {
    uuid installment_id PK, FK
    uuid check_id PK, FK
  }
  allocations {
    uuid allocation_id PK
    uuid installment_id FK, UK
    uuid beneficiary_id FK, UK
    numeric principal
  }
  adjustments {
    uuid allocation_id PK, FK
    text adjustment_ref PK
    text adjustment_code
    numeric amount
  }
  payouts {
    text payment_ref PK
    uuid payee_id FK
    date paid_on
    text currency_code
    numeric paid_amount
  }
  payout_lines {
    text payment_ref PK, FK
    uuid allocation_id PK, FK
    numeric settled_amount
  }
  decisions ||--o{ beneficiary_findings : decision_id
  parties ||--o{ beneficiary_findings : beneficiary_id
  decisions ||..o{ benefit_installments : decision_id
  benefit_installments ||--o{ installment_checks : installment_id
  benefit_checks ||--o{ installment_checks : check_id
  benefit_installments ||..o{ allocations : installment_id
  parties ||..o{ allocations : beneficiary_id
  allocations ||--o{ adjustments : allocation_id
  parties ||..o{ payouts : payee_id
  payouts ||--o{ payout_lines : payment_ref
  allocations ||--o{ payout_lines : allocation_id
```

### 8　來源憑據與引用關係

```mermaid
erDiagram
  direction TB
  evidence_sources {
    text source_code PK
    text source_name
    bigint lock_version
  }
  evidence_types {
    text type_code PK
    text type_name
    bigint lock_version
  }
  evidence_records {
    uuid evidence_id PK
    text source_code FK, UK
    text source_ref UK
    text version_ref UK
    text type_code FK
    uuid issuer_party_id FK
    timestamptz received_at
  }
  item_evidence {
    uuid item_id PK, FK
    uuid evidence_id PK, FK
  }
  diagnosis_evidence {
    uuid incident_id PK, FK
    text diagnosis_code PK, FK
    date confirmed_on PK, FK
    uuid evidence_id PK, FK
  }
  beneficiary_finding_evidence {
    uuid decision_id PK, FK
    uuid beneficiary_id PK, FK
    uuid evidence_id PK, FK
  }
  decision_evidence {
    uuid decision_id PK, FK
    uuid evidence_id PK, FK
  }
  evidence_sources ||..o{ evidence_records : source_code
  evidence_types ||..o{ evidence_records : type_code
  parties |o..o{ evidence_records : issuer_party_id
  submission_items ||--o{ item_evidence : item_id
  evidence_records ||--o{ item_evidence : evidence_id
  evidence_records ||--o{ diagnosis_evidence : evidence_id
  diagnoses ||--o{ diagnosis_evidence : incident_id_diagnosis_code_confirmed_on
  evidence_records ||--o{ beneficiary_finding_evidence : evidence_id
  beneficiary_findings ||--o{ beneficiary_finding_evidence : decision_id_beneficiary_id
  decisions ||--o{ decision_evidence : decision_id
  evidence_records ||--o{ decision_evidence : evidence_id
```

<a id="dictionary"></a>

## 3. 欄位字典

各表列出一列所代表的事實、寫入方式及欄位必要性。必填表示 NOT NULL。PK 為主鍵，UK 為其他候選鍵，FK 為外鍵。

### 1　主體與核身

#### `parties`　一位自然人或一個組織

可更新，須比對更新鎖版次。PK `(party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `party_id` PK | `uuid` | 是 | 主體鍵 | 同名同號仍能分戶 |
| `party_kind` | `text` | 是 | 主體類別 | 核身時分流自然人與組織 |
| `display_name` | `text` | 是 | 登錄名稱 | 供人工辨認同號候選與核對收款人 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一位自然人或一個組織，避免以舊資料覆蓋新值 |

#### `persons`　一位自然人的核身資料

可更新，須比對更新鎖版次。PK `(party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `party_id` PK FK | `uuid` | 是 | 自然人鍵 | 以共用主體鍵承接核身與生存查核 |
| `birth_date` | `date` | 否 | 出生日期 | 自然人重號時比對，缺漏須覆核 |
| `gender_code` | `text` | 否 | 證載性別碼 | 重號時獨立核對，缺漏須覆核 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一位自然人的核身資料，避免以舊資料覆蓋新值 |

- `(party_id)` → `parties(party_id)`

#### `party_identifiers`　一個主體在一個核發範圍持有的一個有效識別

配對增刪，父列更新鎖取自 `parties`。PK `(party_id, identifier_scheme, identifier_value)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `party_id` PK FK | `uuid` | 是 | 持有人 | 允許同號對應不同主體 |
| `identifier_scheme` PK | `text` | 是 | 證件制度碼 | 限定核發法域、機構及證件種類的號碼空間 |
| `identifier_value` PK | `text` | 是 | 標準證號 | 保留前導零以找齊候選 |

- `(party_id)` → `parties(party_id)`

### 2　申請與事故

#### `claim_submissions`　一份收到的申請

可更新，須比對更新鎖版次。PK `(submission_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `submission_id` PK | `uuid` | 是 | 送件鍵 | 串起同一份申請的所有項目 |
| `received_at` | `timestamptz` | 是 | 收件時間 | 確定處理期限起點 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一份收到的申請，避免以舊資料覆蓋新值 |

#### `submission_items`　一份申請中的一項給付請求

可更新，須比對更新鎖版次。PK `(item_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK | `uuid` | 是 | 申請項目鍵 | 同類給付可分次或分人提出 |
| `submission_id` FK | `uuid` | 是 | 送件鍵 | 還原原件包含哪些項目 |
| `benefit_code` | `text` | 是 | 申請給付碼 | 保留申請意圖供分案 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一份申請中的一項給付請求，避免以舊資料覆蓋新值 |

- `(submission_id)` → `claim_submissions(submission_id)`

#### `item_parties`　某項申請的一名關係人及其角色

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, party_id, role_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 申請項目鍵 | 同一送件各項當事人可不同 |
| `party_id` PK FK | `uuid` | 是 | 當事人 | 確認實際申請或代理主體 |
| `role_code` PK | `text` | 是 | 申請角色 | 區分申請人、代理人等法律身分 |

- `(item_id)` → `submission_items(item_id)`
- `(party_id)` → `parties(party_id)`

#### `incidents`　一位被保險人的一次事件

可更新，須比對更新鎖版次。PK `(incident_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_id` PK | `uuid` | 是 | 事故鍵 | 同日同地仍可發生不同事故 |
| `party_id` FK | `uuid` | 是 | 被保險人 | 區分同日事故中的不同受保人 |
| `occurred_on` | `date` | 是 | 事件發生日 | 判斷適用的承保期間 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一位被保險人的一次事件，避免以舊資料覆蓋新值 |

- `(party_id)` → `persons(party_id)`

#### `incident_categories`　一次事故具有的一項性質

配對增刪，父列更新鎖取自 `incidents`。PK `(incident_id, category_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_id` PK FK | `uuid` | 是 | 事故鍵 | 同一事件可並列多種性質 |
| `category_code` PK | `text` | 是 | 性質碼 | 辨別身故、受傷等客觀事件 |

- `(incident_id)` → `incidents(incident_id)`

#### `incident_causes`　一次事故的一項成因

配對增刪，父列更新鎖取自 `incidents`。PK `(incident_id, cause_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_id` PK FK | `uuid` | 是 | 事故鍵 | 容許多項成因並存 |
| `cause_code` PK | `text` | 是 | 成因碼 | 分辨同一事故的疾病及外因 |

- `(incident_id)` → `incidents(incident_id)`

#### `item_incidents`　申請項目涵蓋的一次事故

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, incident_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 申請項目鍵 | 一項給付可引用多起事實 |
| `incident_id` PK FK | `uuid` | 是 | 事故鍵 | 一次事故可用於多項請求 |

- `(item_id)` → `submission_items(item_id)`
- `(incident_id)` → `incidents(incident_id)`

### 3　身故、失能、長照與生存

#### `incident_links`　一個先行事件與後續事件的事實關係

配對增刪，父列更新鎖取自 `incidents`。PK `(prior_id, subsequent_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `prior_id` PK FK | `uuid` | 是 | 先行事件 | 定位原傷害或失蹤事件 |
| `subsequent_id` PK FK | `uuid` | 是 | 後續事件 | 連到後續失能或身故 |

- `(prior_id)` → `incidents(incident_id)`
- `(subsequent_id)` → `incidents(incident_id)`

#### `benefit_checks`　一人於一個基準日按一項判準所作的一次查證

僅新增，保留原紀錄。PK `(check_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `check_id` PK | `uuid` | 是 | 查證鍵 | 複查與前次結果分開留存 |
| `party_id` FK | `uuid` | 是 | 查核對象 | 到期給付可以直接核身而無須事故 |
| `criterion_ref` | `text` | 是 | 版本化判準 | 指明身故確認、生存、失能項別或長照資格 |
| `as_of_date` | `date` | 是 | 判斷基準日 | 辨別身故日、生存基準日或失能生效日 |
| `result_code` | `text` | 是 | 查證結論 | 保留已確認、未證實或條款等級等實際結果 |
| `checked_at` | `timestamptz` | 是 | 查核時間 | 還原改判前後的查證順序 |

- `(party_id)` → `persons(party_id)`

#### `check_incidents`　查證所依據的一次人身事件

僅新增，保留原紀錄。PK `(check_id, incident_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `check_id` PK FK | `uuid` | 是 | 查證鍵 | 可同時採用受傷及後續失能等事件 |
| `incident_id` PK FK | `uuid` | 是 | 事故鍵 | 區分同一人多次出險，生存查核可無事件 |

- `(check_id)` → `benefit_checks(check_id)`
- `(incident_id)` → `incidents(incident_id)`

#### `check_evidence`　一次查證實際使用的一份原件

僅新增，保留原紀錄。PK `(check_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `check_id` PK FK | `uuid` | 是 | 查證鍵 | 隔離初查與複核的憑據 |
| `evidence_id` PK FK | `uuid` | 是 | 原件版本 | 同一份原件可供多項查證 |

- `(check_id)` → `benefit_checks(check_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

### 4　醫療與臨床證據

#### `inpatient_stays`　一次實際入院

可更新，須比對更新鎖版次。PK `(stay_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `stay_id` PK | `uuid` | 是 | 住院鍵 | 區分同一事故的多次住院 |
| `incident_id` FK | `uuid` | 是 | 事故鍵 | 定位該次住院的原因事件 |
| `facility_ref` | `text` | 否 | 院所參照 | 需核實院所資格時連到院所名錄 |
| `admitted_on` | `date` | 是 | 入院日 | 判斷起算日 |
| `discharged_on` | `date` | 否 | 出院日 | 計算已結束的期間，在院或待證時留空 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次實際入院，避免以舊資料覆蓋新值 |

- `(incident_id)` → `incidents(incident_id)`

#### `ward_segments`　一次住院內有精確時間證據的一段病房使用

可更新，須比對更新鎖版次。PK `(stay_id, started_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `stay_id` PK FK | `uuid` | 是 | 住院鍵 | 限制在同一入院期間內分段 |
| `started_at` PK | `timestamptz` | 是 | 入房時間 | 區分同日多次轉房 |
| `ended_at` | `timestamptz` | 否 | 離房時間 | 界定該類病房適用區間，進行中留空 |
| `ward_code` | `text` | 是 | 病房類別 | 依契約判斷適用費率 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次住院內有精確時間證據的一段病房使用，避免以舊資料覆蓋新值 |

- `(stay_id)` → `inpatient_stays(stay_id)`

#### `item_stays`　申請明確指定的一次住院

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, stay_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 申請項目鍵 | 同一事件可分次請領 |
| `stay_id` PK FK | `uuid` | 是 | 住院鍵 | 排除同事件內未申請的其他住院 |

- `(item_id)` → `submission_items(item_id)`
- `(stay_id)` → `inpatient_stays(stay_id)`

#### `diagnoses`　一名事故當事人的一項確診

僅新增，保留原紀錄。PK `(incident_id, diagnosis_code, confirmed_on)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_id` PK FK | `uuid` | 是 | 事故鍵 | 指明診斷屬於哪一事件 |
| `diagnosis_code` PK | `text` | 是 | 診斷碼 | 對照條款承保疾病 |
| `confirmed_on` PK | `date` | 是 | 確診日 | 核對等待期及判定首次確診 |

- `(incident_id)` → `incidents(incident_id)`

#### `procedures`　一次實際處置或手術

可更新，須比對更新鎖版次。PK `(procedure_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `procedure_id` PK | `uuid` | 是 | 處置鍵 | 同日同術式可重複實施 |
| `incident_id` FK | `uuid` | 是 | 事故鍵 | 連到受術者及事件 |
| `procedure_code` | `text` | 是 | 處置碼 | 查對適用手術給付 |
| `performed_on` | `date` | 是 | 實施日 | 判斷保障期間及同日給付限制 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次實際處置或手術，避免以舊資料覆蓋新值 |

- `(incident_id)` → `incidents(incident_id)`

#### `assessments`　一次臨床評估

可更新，須比對更新鎖版次。PK `(assessment_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `assessment_id` PK | `uuid` | 是 | 評估鍵 | 同日重測仍需區別 |
| `incident_id` FK | `uuid` | 是 | 事故鍵 | 確認被評估人及事件 |
| `assessed_on` | `date` | 是 | 評估日 | 判斷結果適用時點 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次臨床評估，避免以舊資料覆蓋新值 |

- `(incident_id)` → `incidents(incident_id)`

#### `assessment_metrics`　某版量表的一項指標

僅新增，保留原紀錄。PK `(instrument_code, version_code, metric_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `instrument_code` PK | `text` | 是 | 量表碼 | 辨別採用哪一套量表 |
| `version_code` PK | `text` | 是 | 版次 | 避免不同計分規則混用 |
| `metric_code` PK | `text` | 是 | 指標碼 | 區分各分項與報告總分 |

#### `assessment_results`　一次評估的一項量測結果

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

#### `medical_receipts`　一張醫療費用憑證

可更新，須比對更新鎖版次。PK `(receipt_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `receipt_ref` PK | `text` | 是 | 憑證鍵 | 跨次申請核對同一張收據 |
| `incident_id` FK | `uuid` | 是 | 事故鍵 | 驗證費用屬於哪次事故 |
| `currency_code` | `text` | 是 | 收據幣別 | 界定原始費用的貨幣 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一張醫療費用憑證，避免以舊資料覆蓋新值 |

- `(incident_id)` → `incidents(incident_id)`

#### `receipt_lines`　一張收據的一行可歸屬單一就醫情境的費用

可更新，須比對更新鎖版次。PK `(receipt_ref, line_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `receipt_ref` PK FK | `text` | 是 | 憑證鍵 | 重建同一張收據的費用 |
| `line_no` PK | `integer` | 是 | 原件行號 | 同類費用可出現多次 |
| `stay_id` FK | `uuid` | 否 | 住院鍵 | 已配對住院費必填，精確連到該次入院 |
| `unlinked_care_code` | `text` | 否 | 未連住院時的就醫類別 | 區分待配對住院、門急診及其他非住院，與住院鍵互斥 |
| `expense_code` | `text` | 是 | 費用碼 | 判斷可賠範圍 |
| `self_paid` | `numeric(22,4)` | 是 | 實付額 | 界定實支實付核算基礎 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一張收據的一行可歸屬單一就醫情境的費用，避免以舊資料覆蓋新值 |

- `(receipt_ref)` → `medical_receipts(receipt_ref)`
- `(stay_id)` → `inpatient_stays(stay_id)`

#### `item_receipt_lines`　一項申請採用的一行醫療費用

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, receipt_ref, line_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 申請項目鍵 | 同張收據可分別申請住院與門診 |
| `receipt_ref` PK FK | `text` | 是 | 憑證鍵 | 指明原始收據 |
| `line_no` PK FK | `integer` | 是 | 原件行號 | 限制本項採用的費用範圍 |

- `(item_id)` → `submission_items(item_id)`
- `(receipt_ref, line_no)` → `receipt_lines(receipt_ref, line_no)`

### 5　保單、承保對象與核定

#### `policy_versions`　一張保單的一個承保版本

僅新增，保留原紀錄。PK `(policy_version_ref)`　UK `(policy_ref, version_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `policy_version_ref` PK | `text` | 是 | 版本鍵 | 使不同案件可引用相同的歷史條款 |
| `policy_ref` UK | `text` | 是 | 保單識別 | 跨版次查詢同一契約的歷次給付 |
| `version_code` UK | `text` | 是 | 版次 | 辨識同張保單的異動先後及來源版號 |

#### `policy_coverages`　特定保單版本內的一項保障

僅新增，保留原紀錄。PK `(coverage_id)`　UK `(policy_version_ref, coverage_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK | `uuid` | 是 | 保障鍵 | 給各版保障獨立識別以防跨版誤掛 |
| `policy_version_ref` FK UK | `text` | 是 | 契約版本 | 鎖定適用的保障內容 |
| `coverage_ref` UK | `text` | 是 | 版內保障項次 | 同一商品在同版可重複投保，按契約明細區分 |

- `(policy_version_ref)` → `policy_versions(policy_version_ref)`

#### `coverage_subjects`　某一保障承保的一名具名或已確認資格的被保險人

僅新增，保留原紀錄。PK `(coverage_id, party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 保障鍵 | 同一人可承保多個主附約 |
| `party_id` PK FK | `uuid` | 是 | 被保險人 | 同一保障可有多名受保人，直接沿用主體鍵 |

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(party_id)` → `persons(party_id)`

#### `policy_roles`　一個保單版本下的一個關係人角色

僅新增，保留原紀錄。PK `(policy_version_ref, party_id, role_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `policy_version_ref` PK FK | `text` | 是 | 版本鍵 | 保留當時的契約關係 |
| `party_id` PK FK | `uuid` | 是 | 關係人 | 辨識要保人與指定受益人等契約關係 |
| `role_code` PK | `text` | 是 | 契約角色 | 一人可同時具備多種身分 |

- `(policy_version_ref)` → `policy_versions(policy_version_ref)`
- `(party_id)` → `parties(party_id)`

#### `policy_claims`　一份按保單版本受理的案件

可更新，須比對更新鎖版次。PK `(claim_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `claim_id` PK | `uuid` | 是 | 案件鍵 | 同一保單可多次出險 |
| `policy_version_ref` FK | `text` | 是 | 承保版本鍵 | 回查給付基準日適用的契約 |
| `currency_code` | `text` | 是 | 核賠幣別 | 界定本案各核定與給付金額 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一份按保單版本受理的案件，避免以舊資料覆蓋新值 |

- `(policy_version_ref)` → `policy_versions(policy_version_ref)`

#### `subclaims`　一案中一個可獨立核定的給付責任

可更新，須比對更新鎖版次。PK `(subclaim_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subclaim_id` PK | `uuid` | 是 | 子案鍵 | 同一保障可分事件審定 |
| `claim_id` FK | `uuid` | 是 | 案件鍵 | 回查適用契約及幣別 |
| `coverage_id` FK | `uuid` | 是 | 適用保障 | 對應受理的主約或附約保障 |
| `party_id` FK | `uuid` | 是 | 被保險人 | 與保障鍵共同驗證該人受保 |
| `benefit_code` | `text` | 是 | 受理給付項目 | 同一保障可含多種責任，依約自動到期也能指定項目 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一案中一個可獨立核定的給付責任，避免以舊資料覆蓋新值 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(coverage_id, party_id)` → `coverage_subjects(coverage_id, party_id)`

#### `item_subclaims`　申請項目與實際受理責任的一個配對

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, subclaim_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 申請項目鍵 | 可分送多張保單 |
| `subclaim_id` PK FK | `uuid` | 是 | 子案鍵 | 允許多個請求合併審查 |

- `(item_id)` → `submission_items(item_id)`
- `(subclaim_id)` → `subclaims(subclaim_id)`

#### `benefit_due_events`　一個子案依約到期的給付基準

可更新，須比對更新鎖版次。PK `(subclaim_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subclaim_id` PK FK | `uuid` | 是 | 子案鍵 | 定位不依賴事故的契約給付 |
| `due_on` | `date` | 是 | 約定到期日 | 核對滿期、生存或年金起領資格 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一個子案依約到期的給付基準，避免以舊資料覆蓋新值 |

- `(subclaim_id)` → `subclaims(subclaim_id)`

#### `decisions`　一次子案核定

僅新增，保留原紀錄。PK `(decision_id)`　UK `(subclaim_id, decided_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK | `uuid` | 是 | 核定鍵 | 讓各項採信依據與給付引用同一版本 |
| `subclaim_id` FK UK | `uuid` | 是 | 子案鍵 | 針對實際給付責任作成決定 |
| `decided_at` UK | `timestamptz` | 是 | 核定時間 | 區分改判並定位付款依據 |
| `decision_code` | `text` | 是 | 裁定結果 | 區別核給、部分核給和拒賠 |
| `reason` | `text` | 否 | 裁定理由 | 拒賠或部分核給時交代依據 |
| `reviewer_ref` | `text` | 是 | 核定人 | 追溯裁定責任 |

- `(subclaim_id)` → `subclaims(subclaim_id)`

#### `reserve_movements`　一筆責任準備金異動

僅新增，保留原紀錄。PK `(posting_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `posting_ref` PK | `text` | 是 | 過帳鍵 | 防止同筆異動重複入帳 |
| `subclaim_id` FK | `uuid` | 是 | 子案鍵 | 按責任回算餘額 |
| `posted_on` | `date` | 是 | 入帳日 | 還原各結帳日餘額 |
| `delta_amount` | `numeric(22,4)` | 是 | 增減金額 | 區分提列與釋放 |

- `(subclaim_id)` → `subclaims(subclaim_id)`

### 6　各項核定依據、豁免與投資給付

#### `decision_causes`　一次核定對一個原因的契約判斷

僅新增，保留原紀錄。PK `(decision_id, incident_id, cause_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 區分各契約或改判對同一原因的認定 |
| `incident_id` PK FK | `uuid` | 是 | 事件鍵 | 與成因碼共同指定事故事實 |
| `cause_code` PK FK | `text` | 是 | 成因碼 | 一案可逐項審查多個原因 |
| `finding_code` | `text` | 是 | 判斷結果 | 辨識近因、促成、排除或不採信 |

- `(decision_id)` → `decisions(decision_id)`
- `(incident_id, cause_code)` → `incident_causes(incident_id, cause_code)`

#### `decision_checks`　核定採納的一項查證結果

僅新增，保留原紀錄。PK `(decision_id, check_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 識別採信的裁定版本 |
| `check_id` PK FK | `uuid` | 是 | 查證鍵 | 一項給付可同時依據多份查證 |
| `basis_role` | `text` | 是 | 採用角色 | 區分此次認定及既往扣抵依據 |

- `(decision_id)` → `decisions(decision_id)`
- `(check_id)` → `benefit_checks(check_id)`

#### `premium_waivers`　一次核定免繳的一段保費

僅新增，保留原紀錄。PK `(decision_id, premium_ref, starts_on)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 回查適用保單及豁免條款 |
| `premium_ref` PK | `text` | 是 | 保費項目 | 分辨主約及不同附約的免繳範圍 |
| `starts_on` PK | `date` | 是 | 首個免繳日 | 界定豁免起點 |
| `ends_before` | `date` | 否 | 恢復繳費日 | 限定免繳期間，無預定終點時留空 |

- `(decision_id)` → `decisions(decision_id)`

#### `fund_redemptions`　一次核定所採用的一筆投資標的贖回成交

僅新增，保留原紀錄。PK `(trade_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `trade_ref` PK | `text` | 是 | 成交識別 | 避免同筆成交重複列入給付 |
| `decision_id` FK | `uuid` | 是 | 核定鍵 | 歸屬該次投資型給付核算 |
| `fund_ref` | `text` | 是 | 標的鍵 | 區別同一保單內多個基金 |
| `valuation_on` | `date` | 是 | 評價日 | 核對適用價格日期 |
| `units` | `numeric(16,6)` | 是 | 贖回單位 | 核對實際減少的持有部位 |
| `proceeds` | `numeric(22,4)` | 是 | 核賠幣實際淨額 | 反映成交、換匯與費用後的入帳結果 |

- `(decision_id)` → `decisions(decision_id)`

### 7　受益權、各期給付與支付

#### `beneficiary_findings`　一次核定對一位候選權利人的認定

僅新增，保留原紀錄。PK `(decision_id, beneficiary_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 改判時保留各版認定 |
| `beneficiary_id` PK FK | `uuid` | 是 | 候選權利人 | 區別實際有權者與未獲分配者 |
| `basis_code` | `text` | 是 | 取得權利依據 | 辨別指定、法定繼承或本人受領 |
| `result_code` | `text` | 是 | 權利結論 | 保留有權、放棄與失格紀錄 |

- `(decision_id)` → `decisions(decision_id)`
- `(beneficiary_id)` → `parties(party_id)`

#### `benefit_installments`　一次核定的一筆應付期次，含一次金

僅新增，保留原紀錄。PK `(installment_id)`　UK `(decision_id, installment_no)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `installment_id` PK | `uuid` | 是 | 應付鍵 | 同一期可分給多位權利人 |
| `decision_id` FK UK | `uuid` | 是 | 核定鍵 | 追溯本次給付依據 |
| `installment_no` UK | `integer` | 是 | 期次 | 辨別同日到期的不同期款 |
| `due_on` | `date` | 是 | 應付日 | 區分應付與實際付款日 |
| `approved_amount` | `numeric(22,4)` | 是 | 本期核定額 | 核對權利人分配總額及未付義務 |

- `(decision_id)` → `decisions(decision_id)`

#### `installment_checks`　一期續付採用的一項查核

僅新增，保留原紀錄。PK `(installment_id, check_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `installment_id` PK FK | `uuid` | 是 | 期款鍵 | 限定續付所屬期次 |
| `check_id` PK FK | `uuid` | 是 | 查證鍵 | 逐期驗證生存、長照或失能狀態 |

- `(installment_id)` → `benefit_installments(installment_id)`
- `(check_id)` → `benefit_checks(check_id)`

#### `allocations`　一期核定中一位權利人的應得本金

僅新增，保留原紀錄。PK `(allocation_id)`　UK `(installment_id, beneficiary_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `allocation_id` PK | `uuid` | 是 | 分配鍵 | 供扣款及分次支付引用 |
| `installment_id` FK UK | `uuid` | 是 | 應付鍵 | 按期確認權利分配 |
| `beneficiary_id` FK UK | `uuid` | 是 | 權利人 | 辨別保險金歸屬與代收 |
| `principal` | `numeric(22,4)` | 是 | 分得本金 | 保存實際分配及尾差 |

- `(installment_id)` → `benefit_installments(installment_id)`
- `(beneficiary_id)` → `parties(party_id)`

#### `adjustments`　一筆分配的單項加減款

僅新增，保留原紀錄。PK `(allocation_id, adjustment_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `allocation_id` PK FK | `uuid` | 是 | 分配鍵 | 確定款項歸屬的權利人 |
| `adjustment_ref` PK | `text` | 是 | 結算明細鍵 | 同一分配內定位多筆同類加減款及計算憑據 |
| `adjustment_code` | `text` | 是 | 加減款類別 | 區分利息、稅費及抵銷等 |
| `amount` | `numeric(22,4)` | 是 | 有號金額 | 加款為正、扣款為負，據以計算應付 |

- `(allocation_id)` → `allocations(allocation_id)`

#### `payouts`　一筆實際完成的撥款

僅新增，保留原紀錄。PK `(payment_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `payment_ref` PK | `text` | 是 | 支付交易鍵 | 回查支付指令並防止重複記帳 |
| `payee_id` FK | `uuid` | 是 | 實收人 | 識別代理或法定代收人 |
| `paid_on` | `date` | 是 | 實付日 | 核對銀行交易時點 |
| `currency_code` | `text` | 是 | 實付幣別 | 辨識跨幣別支付 |
| `paid_amount` | `numeric(22,4)` | 是 | 實付總額 | 保存支付端獨立回報的入帳結果供對帳 |

- `(payee_id)` → `parties(party_id)`

#### `payout_lines`　一筆支付沖銷一筆受益分配的部分

僅新增，保留原紀錄。PK `(payment_ref, allocation_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `payment_ref` PK FK | `text` | 是 | 支付鍵 | 支持合併撥款 |
| `allocation_id` PK FK | `uuid` | 是 | 分配鍵 | 支持同一分配分次支付 |
| `settled_amount` | `numeric(22,4)` | 是 | 核賠幣沖銷額 | 計算該分配尚欠金額 |

- `(payment_ref)` → `payouts(payment_ref)`
- `(allocation_id)` → `allocations(allocation_id)`

### 8　來源憑據與引用關係

#### `evidence_sources`　一個可回查原件的來源系統或通報管道

可更新，須比對更新鎖版次。PK `(source_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `source_code` PK | `text` | 是 | 來源代碼 | 區分不同系統的同號紀錄 |
| `source_name` | `text` | 是 | 來源名稱 | 讓覆核者辨識原件由哪個管道取得 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一個可回查原件的來源系統或通報管道，避免以舊資料覆蓋新值 |

#### `evidence_types`　一種憑據內容類型

可更新，須比對更新鎖版次。PK `(type_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `type_code` PK | `text` | 是 | 類型碼 | 以資料新增診斷書、通報或其他文件種類 |
| `type_name` | `text` | 是 | 類型名稱 | 供核身與理賠顯示憑據意義 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一種憑據內容類型，避免以舊資料覆蓋新值 |

#### `evidence_records`　一份來源文件或訊息的一個不可變版本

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

#### `item_evidence`　一筆申請項目引用的一份憑據

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 申請項目鍵 | 同份送件中只有部分項目可能附有此件 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 申請人檢附的原件 |

- `(item_id)` → `submission_items(item_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

#### `diagnosis_evidence`　一筆確診紀錄引用的一份憑據

僅新增，保留原紀錄。PK `(incident_id, diagnosis_code, confirmed_on, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_id` PK FK | `uuid` | 是 | 事故鍵 | 區分同一人不同事件的確診資料 |
| `diagnosis_code` PK FK | `text` | 是 | 診斷碼 | 限定文件支持的疾病項目 |
| `confirmed_on` PK FK | `date` | 是 | 確診日 | 區分同一疾病不同日期的診斷 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 支持該項確診的診斷書或檢驗報告 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(incident_id, diagnosis_code, confirmed_on)` → `diagnoses(incident_id, diagnosis_code, confirmed_on)`

#### `beneficiary_finding_evidence`　一筆權利認定引用的一份憑據

僅新增，保留原紀錄。PK `(decision_id, beneficiary_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 區分改判前後所採證明 |
| `beneficiary_id` PK FK | `uuid` | 是 | 候選權利人 | 避免在不同繼承人間錯用文件 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 該權利人的指定、身分或放棄證明 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(decision_id, beneficiary_id)` → `beneficiary_findings(decision_id, beneficiary_id)`

#### `decision_evidence`　一筆核定引用的一份憑據

僅新增，保留原紀錄。PK `(decision_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 留存特定核定版本直接引用的證明 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 裁定直接援引的其他憑據 |

- `(decision_id)` → `decisions(decision_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="normal"></a>

## 4. 正規化與函數相依

按 BR-01 至 BR-08，表列的每組候選鍵都決定全列，第一組為主鍵。主屬性取所有候選鍵的聯集。各欄取單一值，重複項目分列。在未另有獨立業務相依的假設下，非主屬性依賴完整候選鍵，非平凡相依的決定項均為超鍵。下列結論限於上述假設。

|表|候選鍵|由完整鍵決定的非主屬性|依據與結論|
|---|---|---|---|
| `parties` | (party_id) | party_kind, display_name, lock_version | BR-01 通過 |
| `persons` | (party_id) | birth_date, gender_code, lock_version | BR-01 通過 |
| `party_identifiers` | (party_id, identifier_scheme, identifier_value) | 全為主屬性 | BR-01 通過 |
| `claim_submissions` | (submission_id) | received_at, lock_version | BR-02 通過 |
| `submission_items` | (item_id) | submission_id, benefit_code, lock_version | BR-02 通過 |
| `item_parties` | (item_id, party_id, role_code) | 全為主屬性 | BR-02 通過 |
| `incidents` | (incident_id) | party_id, occurred_on, lock_version | BR-02 通過 |
| `incident_categories` | (incident_id, category_code) | 全為主屬性 | BR-02 通過 |
| `incident_causes` | (incident_id, cause_code) | 全為主屬性 | BR-02 通過 |
| `item_incidents` | (item_id, incident_id) | 全為主屬性 | BR-02 通過 |
| `incident_links` | (prior_id, subsequent_id) | 全為主屬性 | BR-03 通過 |
| `benefit_checks` | (check_id) | party_id, criterion_ref, as_of_date, result_code, checked_at | BR-03 通過 |
| `check_incidents` | (check_id, incident_id) | 全為主屬性 | BR-03 通過 |
| `check_evidence` | (check_id, evidence_id) | 全為主屬性 | BR-03 通過 |
| `inpatient_stays` | (stay_id) | incident_id, facility_ref, admitted_on, discharged_on, lock_version | BR-04 通過 |
| `ward_segments` | (stay_id, started_at) | ended_at, ward_code, lock_version | BR-04 通過 |
| `item_stays` | (item_id, stay_id) | 全為主屬性 | BR-04 通過 |
| `diagnoses` | (incident_id, diagnosis_code, confirmed_on) | 全為主屬性 | BR-04 通過 |
| `procedures` | (procedure_id) | incident_id, procedure_code, performed_on, lock_version | BR-04 通過 |
| `assessments` | (assessment_id) | incident_id, assessed_on, lock_version | BR-04 通過 |
| `assessment_metrics` | (instrument_code, version_code, metric_code) | 全為主屬性 | BR-04 通過 |
| `assessment_results` | (assessment_id, instrument_code, version_code, metric_code) | measured_value, lock_version | BR-04 通過 |
| `medical_receipts` | (receipt_ref) | incident_id, currency_code, lock_version | BR-04 通過 |
| `receipt_lines` | (receipt_ref, line_no) | stay_id, unlinked_care_code, expense_code, self_paid, lock_version | BR-04 通過 |
| `item_receipt_lines` | (item_id, receipt_ref, line_no) | 全為主屬性 | BR-04 通過 |
| `policy_versions` | (policy_version_ref)、(policy_ref, version_code) | 全為主屬性 | BR-05 通過 |
| `policy_coverages` | (coverage_id)、(policy_version_ref, coverage_ref) | 全為主屬性 | BR-05 通過 |
| `coverage_subjects` | (coverage_id, party_id) | 全為主屬性 | BR-05 通過 |
| `policy_roles` | (policy_version_ref, party_id, role_code) | 全為主屬性 | BR-05 通過 |
| `policy_claims` | (claim_id) | policy_version_ref, currency_code, lock_version | BR-05 通過 |
| `subclaims` | (subclaim_id) | claim_id, coverage_id, party_id, benefit_code, lock_version | BR-05 通過 |
| `item_subclaims` | (item_id, subclaim_id) | 全為主屬性 | BR-05 通過 |
| `benefit_due_events` | (subclaim_id) | due_on, lock_version | BR-05 通過 |
| `decisions` | (decision_id)、(subclaim_id, decided_at) | decision_code, reason, reviewer_ref | BR-05 通過 |
| `reserve_movements` | (posting_ref) | subclaim_id, posted_on, delta_amount | BR-05 通過 |
| `decision_causes` | (decision_id, incident_id, cause_code) | finding_code | BR-06 通過 |
| `decision_checks` | (decision_id, check_id) | basis_role | BR-06 通過 |
| `premium_waivers` | (decision_id, premium_ref, starts_on) | ends_before | BR-06 通過 |
| `fund_redemptions` | (trade_ref) | decision_id, fund_ref, valuation_on, units, proceeds | BR-06 通過 |
| `beneficiary_findings` | (decision_id, beneficiary_id) | basis_code, result_code | BR-07 通過 |
| `benefit_installments` | (installment_id)、(decision_id, installment_no) | due_on, approved_amount | BR-07 通過 |
| `installment_checks` | (installment_id, check_id) | 全為主屬性 | BR-07 通過 |
| `allocations` | (allocation_id)、(installment_id, beneficiary_id) | principal | BR-07 通過 |
| `adjustments` | (allocation_id, adjustment_ref) | adjustment_code, amount | BR-07 通過 |
| `payouts` | (payment_ref) | payee_id, paid_on, currency_code, paid_amount | BR-07 通過 |
| `payout_lines` | (payment_ref, allocation_id) | settled_amount | BR-07 通過 |
| `evidence_sources` | (source_code) | source_name, lock_version | BR-08 通過 |
| `evidence_types` | (type_code) | type_name, lock_version | BR-08 通過 |
| `evidence_records` | (evidence_id)、(source_code, source_ref, version_ref) | type_code, issuer_party_id, received_at | BR-08 通過 |
| `item_evidence` | (item_id, evidence_id) | 全為主屬性 | BR-08 通過 |
| `diagnosis_evidence` | (incident_id, diagnosis_code, confirmed_on, evidence_id) | 全為主屬性 | BR-08 通過 |
| `beneficiary_finding_evidence` | (decision_id, beneficiary_id, evidence_id) | 全為主屬性 | BR-08 通過 |
| `decision_evidence` | (decision_id, evidence_id) | 全為主屬性 | BR-08 通過 |

例如住院鍵決定事件鍵，事件鍵決定被保險人及日期。因此住院列只參照事件。契約到期的被保險人由子案取得。若實際商品規定核賠幣別固定依賴保單版本，應改從版本取得。精簡版未保留通用版全部事實，兩者不可無損互轉。

<a id="cases"></a>

## 5. 寫入規則與驗收案例

### 更新鎖與歷史

17 張可修改表使用 `lock_version bigint not null default 1`。讀取後更新時，WHERE 要同時比對完整主鍵及原版次，SET 將原版次加一，且須恰好更新一列。若更新零列或隔離衝突，回滾並重新核對。觸發器檢查版次遞增，無法替呼叫端檢查 WHERE 條件。契約、量表與文件版次均獨立於列更新鎖。

10 張配對表只許新增及刪除。服務在同一交易先比對並更新字典指定的父列版次。前後事件關係以先行事件為管理端。26 張只新增表保留查證、核定、支付及快照原始紀錄。禁止一般寫入端執行 TRUNCATE，或改寫已採信的資料。已支付案件改判時須先處理歷次款項與差額，不能直接加總各版核定。

### 收據檢視表 v_receipt_care

|輸出欄位|型別|用途|
|---|---|---|
|receipt_ref|text|定位原收據|
|care_scope|text|INPATIENT 純住院、NON_INPATIENT 純非住院、MIXED 混合、UNKNOWN 待查。已知兩類即屬混合，其餘含未知行或無明細時待查|
|stay_count|bigint|不同已配對住院的次數|
|unresolved_lines|bigint|缺少就醫情境或已知住院但尚未配對的費用行數|
|mismatched_lines|bigint|收據與所連住院屬不同事件的行數|

已連住院的費用只填 stay_id。待配對住院填 INPATIENT，門診填 OUTPATIENT，急診填 EMERGENCY，其他已確認非住院填 OTHER，未辨識則兩欄均空。申請採用的每一行都要查核，檢視表只提示異常。

### 靜態案例

|場景|預期結果與責任|
|---|---|
|不同保單版本誤配|子案版本觸發器拒絕。即使版本相同，未承保的人與保障組合亦由複合外鍵拒絕|
|同號兩人|可各自持有相同制度與證號。服務禁止自動合併，並確認 persons 只對應 PERSON 主體|
|公會通報後補死亡證明|第一次查證僅通報，第二次另建查證並引用兩份來源。服務核對人、事件、基準日和證明效力後才可核給|
|一次申請住院、手術及失能|一筆送件、三個項目，可共用同一事故。按保障分案，服務核對所有事件、原因與查證均適用本案，禁止因多對多連接重複計算|
|收據含住院 A 兩行、住院 B 一行及門診一行|檢視表為 MIXED、兩次住院。只申請 B 時只連 B 的費用行。服務拒絕跨事件、病房區間重疊及尚未配對的住院費用核付|
|巴氏量表原件載明 85 分|量表、版次、總分指標在目錄登錄，結果記 85。未施測不建結果，僅可由分項推算的總分不另存|
|失能加重及純豁免|若本次權利 50 萬且既付 30 萬，依條款只核差額 20 萬。純豁免只建免繳明細。服務阻止拒賠或純豁免產生現金期款|
|滿期或年金|免建事故與送件。依保障對象及條款指定受查人查核，需生存或持續失能證明時，缺證不得撥款|
|兩名受益人|核給 100 萬可分 60 萬及 40 萬。服務確認同版有權者各期本金合計等於核定額，代理人僅列實際收款人|
|分次支付|先按分配鍵分別彙總加減款和沖銷額，再以本金加有號加減款減沖銷額得未付額。不得超付，跨幣支付另核對換匯憑據。準備金按子案與截止日加總異動|

跨表與跨列規則須由服務在同一交易內鎖定相關紀錄並驗證。資料庫外鍵檢查引用存在，不保證查證有足夠證據或所有必備子列都已建立。

<a id="ddl"></a>

## 6. PostgreSQL 16 完整建置 DDL

依相依順序建置，使用空白且受信任的 schema、固定搜尋路徑及 PL/pgSQL。識別鍵與業務時間由寫入端提供。未附資料種子與移轉程式。僅做靜態文字檢查，未執行 SQL 或渲染 Mermaid。

```sql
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

create table party_identifiers (
    party_id uuid not null,
    identifier_scheme text not null,
    identifier_value text not null,
    primary key (party_id, identifier_scheme, identifier_value),
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (btrim(identifier_scheme) <> ''),
    check (btrim(identifier_value) <> '')
);

create table evidence_sources (
    source_code text not null,
    source_name text not null,
    lock_version bigint not null default 1,
    primary key (source_code),
    check (btrim(source_code) <> ''),
    check (btrim(source_name) <> ''),
    check (lock_version >= 1)
);

create table evidence_types (
    type_code text not null,
    type_name text not null,
    lock_version bigint not null default 1,
    primary key (type_code),
    check (btrim(type_code) <> ''),
    check (btrim(type_name) <> ''),
    check (lock_version >= 1)
);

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

create table claim_submissions (
    submission_id uuid not null,
    received_at timestamptz not null,
    lock_version bigint not null default 1,
    primary key (submission_id),
    check (lock_version >= 1)
);

create table submission_items (
    item_id uuid not null,
    submission_id uuid not null,
    benefit_code text not null,
    lock_version bigint not null default 1,
    primary key (item_id),
    foreign key (submission_id) references claim_submissions (submission_id) on delete restrict,
    check (btrim(benefit_code) <> ''),
    check (lock_version >= 1)
);

create table item_parties (
    item_id uuid not null,
    party_id uuid not null,
    role_code text not null,
    primary key (item_id, party_id, role_code),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (btrim(role_code) <> '')
);

create table incidents (
    incident_id uuid not null,
    party_id uuid not null,
    occurred_on date not null,
    lock_version bigint not null default 1,
    primary key (incident_id),
    foreign key (party_id) references persons (party_id) on delete restrict,
    check (lock_version >= 1)
);

create table incident_categories (
    incident_id uuid not null,
    category_code text not null,
    primary key (incident_id, category_code),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    check (btrim(category_code) <> '')
);

create table incident_causes (
    incident_id uuid not null,
    cause_code text not null,
    primary key (incident_id, cause_code),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    check (btrim(cause_code) <> '')
);

create table item_incidents (
    item_id uuid not null,
    incident_id uuid not null,
    primary key (item_id, incident_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (incident_id) references incidents (incident_id) on delete restrict
);

create table incident_links (
    prior_id uuid not null,
    subsequent_id uuid not null,
    primary key (prior_id, subsequent_id),
    foreign key (prior_id) references incidents (incident_id) on delete restrict,
    foreign key (subsequent_id) references incidents (incident_id) on delete restrict,
    check (prior_id <> subsequent_id)
);

create table benefit_checks (
    check_id uuid not null,
    party_id uuid not null,
    criterion_ref text not null,
    as_of_date date not null,
    result_code text not null,
    checked_at timestamptz not null,
    primary key (check_id),
    foreign key (party_id) references persons (party_id) on delete restrict,
    check (btrim(criterion_ref) <> ''),
    check (btrim(result_code) <> '')
);

create table check_incidents (
    check_id uuid not null,
    incident_id uuid not null,
    primary key (check_id, incident_id),
    foreign key (check_id) references benefit_checks (check_id) on delete restrict,
    foreign key (incident_id) references incidents (incident_id) on delete restrict
);

create table check_evidence (
    check_id uuid not null,
    evidence_id uuid not null,
    primary key (check_id, evidence_id),
    foreign key (check_id) references benefit_checks (check_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table inpatient_stays (
    stay_id uuid not null,
    incident_id uuid not null,
    facility_ref text,
    admitted_on date not null,
    discharged_on date,
    lock_version bigint not null default 1,
    primary key (stay_id),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    check (btrim(facility_ref) <> ''),
    check (discharged_on >= admitted_on),
    check (lock_version >= 1)
);

create table ward_segments (
    stay_id uuid not null,
    started_at timestamptz not null,
    ended_at timestamptz,
    ward_code text not null,
    lock_version bigint not null default 1,
    primary key (stay_id, started_at),
    foreign key (stay_id) references inpatient_stays (stay_id) on delete restrict,
    check (btrim(ward_code) <> ''),
    check (ended_at > started_at),
    check (lock_version >= 1)
);

create table item_stays (
    item_id uuid not null,
    stay_id uuid not null,
    primary key (item_id, stay_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (stay_id) references inpatient_stays (stay_id) on delete restrict
);

create table diagnoses (
    incident_id uuid not null,
    diagnosis_code text not null,
    confirmed_on date not null,
    primary key (incident_id, diagnosis_code, confirmed_on),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    check (btrim(diagnosis_code) <> '')
);

create table procedures (
    procedure_id uuid not null,
    incident_id uuid not null,
    procedure_code text not null,
    performed_on date not null,
    lock_version bigint not null default 1,
    primary key (procedure_id),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    check (btrim(procedure_code) <> ''),
    check (lock_version >= 1)
);

create table assessments (
    assessment_id uuid not null,
    incident_id uuid not null,
    assessed_on date not null,
    lock_version bigint not null default 1,
    primary key (assessment_id),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    check (lock_version >= 1)
);

create table assessment_metrics (
    instrument_code text not null,
    version_code text not null,
    metric_code text not null,
    primary key (instrument_code, version_code, metric_code),
    check (btrim(instrument_code) <> ''),
    check (btrim(version_code) <> ''),
    check (btrim(metric_code) <> '')
);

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

create table medical_receipts (
    receipt_ref text not null,
    incident_id uuid not null,
    currency_code text not null,
    lock_version bigint not null default 1,
    primary key (receipt_ref),
    foreign key (incident_id) references incidents (incident_id) on delete restrict,
    check (btrim(receipt_ref) <> ''),
    check (btrim(currency_code) <> ''),
    check (lock_version >= 1)
);

create table receipt_lines (
    receipt_ref text not null,
    line_no integer not null,
    stay_id uuid,
    unlinked_care_code text,
    expense_code text not null,
    self_paid numeric(22,4) not null,
    lock_version bigint not null default 1,
    primary key (receipt_ref, line_no),
    foreign key (receipt_ref) references medical_receipts (receipt_ref) on delete restrict,
    foreign key (stay_id) references inpatient_stays (stay_id) on delete restrict,
    check (btrim(receipt_ref) <> ''),
    check (btrim(unlinked_care_code) <> ''),
    check (btrim(expense_code) <> ''),
    check (self_paid <> 'NaN'::numeric),
    check (line_no > 0),
    check (self_paid >= 0),
    check (stay_id is null or unlinked_care_code is null),
    check (unlinked_care_code in ('INPATIENT','OUTPATIENT','EMERGENCY','OTHER')),
    check (lock_version >= 1)
);

create table item_receipt_lines (
    item_id uuid not null,
    receipt_ref text not null,
    line_no integer not null,
    primary key (item_id, receipt_ref, line_no),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (receipt_ref, line_no) references receipt_lines (receipt_ref, line_no) on delete restrict,
    check (btrim(receipt_ref) <> '')
);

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

create table policy_coverages (
    coverage_id uuid not null,
    policy_version_ref text not null,
    coverage_ref text not null,
    primary key (coverage_id),
    unique (policy_version_ref, coverage_ref),
    foreign key (policy_version_ref) references policy_versions (policy_version_ref) on delete restrict,
    check (btrim(policy_version_ref) <> ''),
    check (btrim(coverage_ref) <> '')
);

create table coverage_subjects (
    coverage_id uuid not null,
    party_id uuid not null,
    primary key (coverage_id, party_id),
    foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
    foreign key (party_id) references persons (party_id) on delete restrict
);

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

create table subclaims (
    subclaim_id uuid not null,
    claim_id uuid not null,
    coverage_id uuid not null,
    party_id uuid not null,
    benefit_code text not null,
    lock_version bigint not null default 1,
    primary key (subclaim_id),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (coverage_id, party_id) references coverage_subjects (coverage_id, party_id) on delete restrict,
    check (btrim(benefit_code) <> ''),
    check (lock_version >= 1)
);

create table item_subclaims (
    item_id uuid not null,
    subclaim_id uuid not null,
    primary key (item_id, subclaim_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (subclaim_id) references subclaims (subclaim_id) on delete restrict
);

create table benefit_due_events (
    subclaim_id uuid not null,
    due_on date not null,
    lock_version bigint not null default 1,
    primary key (subclaim_id),
    foreign key (subclaim_id) references subclaims (subclaim_id) on delete restrict,
    check (lock_version >= 1)
);

create table decisions (
    decision_id uuid not null,
    subclaim_id uuid not null,
    decided_at timestamptz not null,
    decision_code text not null,
    reason text,
    reviewer_ref text not null,
    primary key (decision_id),
    unique (subclaim_id, decided_at),
    foreign key (subclaim_id) references subclaims (subclaim_id) on delete restrict,
    check (btrim(decision_code) <> ''),
    check (btrim(reason) <> ''),
    check (btrim(reviewer_ref) <> ''),
    check (decision_code in ('APPROVED','PARTIAL','DENIED')),
    check (decision_code = 'APPROVED' or reason is not null)
);

create table reserve_movements (
    posting_ref text not null,
    subclaim_id uuid not null,
    posted_on date not null,
    delta_amount numeric(22,4) not null,
    primary key (posting_ref),
    foreign key (subclaim_id) references subclaims (subclaim_id) on delete restrict,
    check (btrim(posting_ref) <> ''),
    check (delta_amount <> 'NaN'::numeric),
    check (delta_amount <> 0)
);

create table decision_causes (
    decision_id uuid not null,
    incident_id uuid not null,
    cause_code text not null,
    finding_code text not null,
    primary key (decision_id, incident_id, cause_code),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    foreign key (incident_id, cause_code) references incident_causes (incident_id, cause_code) on delete restrict,
    check (btrim(cause_code) <> ''),
    check (btrim(finding_code) <> '')
);

create table decision_checks (
    decision_id uuid not null,
    check_id uuid not null,
    basis_role text not null,
    primary key (decision_id, check_id),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    foreign key (check_id) references benefit_checks (check_id) on delete restrict,
    check (btrim(basis_role) <> ''),
    check (basis_role in ('CURRENT','PRIOR'))
);

create table premium_waivers (
    decision_id uuid not null,
    premium_ref text not null,
    starts_on date not null,
    ends_before date,
    primary key (decision_id, premium_ref, starts_on),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    check (btrim(premium_ref) <> ''),
    check (ends_before > starts_on)
);

create table fund_redemptions (
    trade_ref text not null,
    decision_id uuid not null,
    fund_ref text not null,
    valuation_on date not null,
    units numeric(16,6) not null,
    proceeds numeric(22,4) not null,
    primary key (trade_ref),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    check (btrim(trade_ref) <> ''),
    check (btrim(fund_ref) <> ''),
    check (units <> 'NaN'::numeric),
    check (proceeds <> 'NaN'::numeric),
    check (units > 0 and proceeds >= 0)
);

create table beneficiary_findings (
    decision_id uuid not null,
    beneficiary_id uuid not null,
    basis_code text not null,
    result_code text not null,
    primary key (decision_id, beneficiary_id),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    foreign key (beneficiary_id) references parties (party_id) on delete restrict,
    check (btrim(basis_code) <> ''),
    check (btrim(result_code) <> ''),
    check (result_code in ('ELIGIBLE','WAIVED','INELIGIBLE'))
);

create table benefit_installments (
    installment_id uuid not null,
    decision_id uuid not null,
    installment_no integer not null,
    due_on date not null,
    approved_amount numeric(22,4) not null,
    primary key (installment_id),
    unique (decision_id, installment_no),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    check (approved_amount <> 'NaN'::numeric),
    check (installment_no > 0 and approved_amount > 0)
);

create table installment_checks (
    installment_id uuid not null,
    check_id uuid not null,
    primary key (installment_id, check_id),
    foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
    foreign key (check_id) references benefit_checks (check_id) on delete restrict
);

create table allocations (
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

create table adjustments (
    allocation_id uuid not null,
    adjustment_ref text not null,
    adjustment_code text not null,
    amount numeric(22,4) not null,
    primary key (allocation_id, adjustment_ref),
    foreign key (allocation_id) references allocations (allocation_id) on delete restrict,
    check (btrim(adjustment_ref) <> ''),
    check (btrim(adjustment_code) <> ''),
    check (amount <> 'NaN'::numeric),
    check (amount <> 0)
);

create table payouts (
    payment_ref text not null,
    payee_id uuid not null,
    paid_on date not null,
    currency_code text not null,
    paid_amount numeric(22,4) not null,
    primary key (payment_ref),
    foreign key (payee_id) references parties (party_id) on delete restrict,
    check (btrim(payment_ref) <> ''),
    check (btrim(currency_code) <> ''),
    check (paid_amount <> 'NaN'::numeric),
    check (paid_amount > 0)
);

create table payout_lines (
    payment_ref text not null,
    allocation_id uuid not null,
    settled_amount numeric(22,4) not null,
    primary key (payment_ref, allocation_id),
    foreign key (payment_ref) references payouts (payment_ref) on delete restrict,
    foreign key (allocation_id) references allocations (allocation_id) on delete restrict,
    check (btrim(payment_ref) <> ''),
    check (settled_amount <> 'NaN'::numeric),
    check (settled_amount > 0)
);

create table item_evidence (
    item_id uuid not null,
    evidence_id uuid not null,
    primary key (item_id, evidence_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table diagnosis_evidence (
    incident_id uuid not null,
    diagnosis_code text not null,
    confirmed_on date not null,
    evidence_id uuid not null,
    primary key (incident_id, diagnosis_code, confirmed_on, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (incident_id, diagnosis_code, confirmed_on) references diagnoses (incident_id, diagnosis_code, confirmed_on) on delete restrict,
    check (btrim(diagnosis_code) <> '')
);

create table beneficiary_finding_evidence (
    decision_id uuid not null,
    beneficiary_id uuid not null,
    evidence_id uuid not null,
    primary key (decision_id, beneficiary_id, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (decision_id, beneficiary_id) references beneficiary_findings (decision_id, beneficiary_id) on delete restrict
);

create table decision_evidence (
    decision_id uuid not null,
    evidence_id uuid not null,
    primary key (decision_id, evidence_id),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create index ix_submission_items_submission_id on submission_items (submission_id);
create index ix_item_parties_party_id on item_parties (party_id);
create index ix_incidents_party_id on incidents (party_id);
create index ix_item_incidents_incident_id on item_incidents (incident_id);
create index ix_incident_links_subsequent_id on incident_links (subsequent_id);
create index ix_benefit_checks_party_id on benefit_checks (party_id);
create index ix_check_incidents_incident_id on check_incidents (incident_id);
create index ix_check_evidence_evidence_id on check_evidence (evidence_id);
create index ix_inpatient_stays_incident_id on inpatient_stays (incident_id);
create index ix_item_stays_stay_id on item_stays (stay_id);
create index ix_procedures_incident_id on procedures (incident_id);
create index ix_assessments_incident_id on assessments (incident_id);
create index ix_assessment_results_instrument_code on assessment_results (instrument_code, version_code, metric_code);
create index ix_medical_receipts_incident_id on medical_receipts (incident_id);
create index ix_receipt_lines_stay_id on receipt_lines (stay_id);
create index ix_item_receipt_lines_receipt_ref on item_receipt_lines (receipt_ref, line_no);
create index ix_coverage_subjects_party_id on coverage_subjects (party_id);
create index ix_policy_roles_party_id on policy_roles (party_id);
create index ix_policy_claims_policy_version_ref on policy_claims (policy_version_ref);
create index ix_subclaims_claim_id on subclaims (claim_id);
create index ix_subclaims_coverage_id on subclaims (coverage_id, party_id);
create index ix_item_subclaims_subclaim_id on item_subclaims (subclaim_id);
create index ix_reserve_movements_subclaim_id on reserve_movements (subclaim_id);
create index ix_decision_causes_incident_id on decision_causes (incident_id, cause_code);
create index ix_decision_checks_check_id on decision_checks (check_id);
create index ix_fund_redemptions_decision_id on fund_redemptions (decision_id);
create index ix_beneficiary_findings_beneficiary_id on beneficiary_findings (beneficiary_id);
create index ix_installment_checks_check_id on installment_checks (check_id);
create index ix_allocations_beneficiary_id on allocations (beneficiary_id);
create index ix_payouts_payee_id on payouts (payee_id);
create index ix_payout_lines_allocation_id on payout_lines (allocation_id);
create index ix_evidence_records_type_code on evidence_records (type_code);
create index ix_evidence_records_issuer_party_id on evidence_records (issuer_party_id);
create index ix_item_evidence_evidence_id on item_evidence (evidence_id);
create index ix_diagnosis_evidence_evidence_id on diagnosis_evidence (evidence_id);
create index ix_beneficiary_finding_evidence_evidence_id on beneficiary_finding_evidence (evidence_id);
create index ix_decision_evidence_evidence_id on decision_evidence (evidence_id);
create index ix_identifier_lookup on party_identifiers (identifier_scheme, identifier_value);

-- 已建立的案件與保障固定所屬版本，改版須另建。
create function prevent_version_move() returns trigger
language plpgsql as $$
begin
    if new.policy_version_ref is distinct from old.policy_version_ref then
        raise exception 'Policy version cannot be reassigned';
    end if;
    return new;
end;
$$;

create trigger fix_claim_version before update on policy_claims
for each row execute function prevent_version_move();

create function check_subclaim_version() returns trigger
language plpgsql as $$
begin
    if not exists (
        select 1 from policy_claims c
        join policy_coverages g on g.policy_version_ref = c.policy_version_ref
        where c.claim_id = new.claim_id and g.coverage_id = new.coverage_id
        for key share of c, g
    ) then
        raise exception 'Coverage and claim must use the same policy version';
    end if;
    return new;
end;
$$;

create trigger ck_subclaim_version before insert or update on subclaims
for each row execute function check_subclaim_version();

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

create trigger write_evidence_sources before insert or update or delete on evidence_sources
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_evidence_types before insert or update or delete on evidence_types
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_claim_submissions before insert or update or delete on claim_submissions
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_submission_items before insert or update or delete on submission_items
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_incidents before insert or update or delete on incidents
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_inpatient_stays before insert or update or delete on inpatient_stays
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_ward_segments before insert or update or delete on ward_segments
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_procedures before insert or update or delete on procedures
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_assessments before insert or update or delete on assessments
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_assessment_results before insert or update or delete on assessment_results
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_medical_receipts before insert or update or delete on medical_receipts
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_receipt_lines before insert or update or delete on receipt_lines
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_policy_claims before insert or update or delete on policy_claims
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_subclaims before insert or update or delete on subclaims
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_benefit_due_events before insert or update or delete on benefit_due_events
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_party_identifiers before update on party_identifiers
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_parties before update on item_parties
for each row execute function enforce_row_write_mode('LINK');

create trigger write_incident_categories before update on incident_categories
for each row execute function enforce_row_write_mode('LINK');

create trigger write_incident_causes before update on incident_causes
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_incidents before update on item_incidents
for each row execute function enforce_row_write_mode('LINK');

create trigger write_incident_links before update on incident_links
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_stays before update on item_stays
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_receipt_lines before update on item_receipt_lines
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_subclaims before update on item_subclaims
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_evidence before update on item_evidence
for each row execute function enforce_row_write_mode('LINK');

create trigger write_evidence_records before update or delete on evidence_records
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_diagnoses before update or delete on diagnoses
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_assessment_metrics before update or delete on assessment_metrics
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_policy_versions before update or delete on policy_versions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_policy_coverages before update or delete on policy_coverages
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_coverage_subjects before update or delete on coverage_subjects
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_policy_roles before update or delete on policy_roles
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decisions before update or delete on decisions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_reserve_movements before update or delete on reserve_movements
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_causes before update or delete on decision_causes
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_premium_waivers before update or delete on premium_waivers
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_fund_redemptions before update or delete on fund_redemptions
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_beneficiary_findings before update or delete on beneficiary_findings
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_benefit_installments before update or delete on benefit_installments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_allocations before update or delete on allocations
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_adjustments before update or delete on adjustments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_payouts before update or delete on payouts
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_payout_lines before update or delete on payout_lines
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_diagnosis_evidence before update or delete on diagnosis_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_beneficiary_finding_evidence before update or delete on beneficiary_finding_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_evidence before update or delete on decision_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_check_incidents before update or delete on check_incidents
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_benefit_checks before update or delete on benefit_checks
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_check_evidence before update or delete on check_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_checks before update or delete on decision_checks
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_installment_checks before update or delete on installment_checks
for each row execute function enforce_row_write_mode('APPEND');

create view v_receipt_care as
select r.receipt_ref,
       case
         when count(l.line_no) = 0 then 'UNKNOWN'
         when bool_or(l.stay_id is not null or l.unlinked_care_code = 'INPATIENT')
          and bool_or(l.unlinked_care_code in ('OUTPATIENT','EMERGENCY','OTHER')) then 'MIXED'
         when bool_or(l.stay_id is null and l.unlinked_care_code is null) then 'UNKNOWN'
         when bool_or(l.stay_id is not null or l.unlinked_care_code = 'INPATIENT') then 'INPATIENT'
         else 'NON_INPATIENT'
       end as care_scope,
       count(distinct l.stay_id) as stay_count,
       count(*) filter (where l.line_no is not null and l.stay_id is null
         and (l.unlinked_care_code is null or l.unlinked_care_code = 'INPATIENT')) as unresolved_lines,
       count(*) filter (where s.incident_id <> r.incident_id) as mismatched_lines
from medical_receipts r
left join receipt_lines l on l.receipt_ref = r.receipt_ref
left join inpatient_stays s on s.stay_id = l.stay_id
group by r.receipt_ref;
```
