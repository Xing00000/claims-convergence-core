# 通用人身保險、財產保險與責任保險理賠模型 v0.0.1

PostgreSQL 16 · 78 張表 · 275 個實體欄位 · 54 個明建索引 · 1 個檢視表

[通用更新鎖](#locking) · [憑據串接](#evidence) · [承保標的](#subjects) · [給付範圍](#rules) · [關係圖](#erd) · [逐欄字典](#fields) · [正規化](#fd) · [驗收案例](#checks) · [完整 DDL](#ddl)

<a id="rules"></a>

## 1. 從給付責任決定需要的資料

理賠從保單案件和給付子案開始。事故申請透過申請項目連到事件。依約到期可直接建立子案，無須虛構事故、就醫紀錄或送件。每一子案獨立核定。**下列非醫療給付均可在住院、病房、診斷、手術、量表及收據表完全空白時完成核定。**

|給付情境|要保存的獨立事實|核定與執行|
|---|---|---|
|一般身故、宣告死亡、喪葬費用|事件記死亡日，`death_findings` 逐次登錄通報、證明或宣告及撤銷。宣告所定死亡日與查證時間分開|用 `decision_deaths` 指定採信版本。喪葬若依實支核付，費用證明與限額計算回查理算來源|
|意外身故或傷害|受傷和死亡可分兩個日期，`incident_links` 串聯事件，`incident_causes` 逐筆記成因|不同保障分案，`decision_causes` 分別記各原因是否採信，不能由身故分類直接推定意外責任|
|失能、加重、工作能力喪失|用 `functional_findings` 逐項記版本化判準、等級或能力結果、生效日及憑據|用 `decision_findings` 分別指向既往及本次認定，補差額以本次核定為準|
|長期照護、失能扶助|保存起始資格與複評，每次複評可有多項結果|每期以 `installment_findings` 連結實際採用的複評，未達續付條件不可撥款|
|滿期、生存、祝壽|用 `benefit_due_events` 保存條款到期日和受查人。需要生存條件時以 `survival_checks` 留證|用 `decision_survival` 鎖定核定時證明，核准後按權利人分配|
|年金、分期保險金|一個起領子案，`benefit_installments` 每期一列|保證期與需查生存的期次依條款分開處理。`installment_survival` 保存當期查核|
|保費豁免|用 `premium_waivers` 逐筆記錄免繳的主附約保費項目與期間|核准後通知保費系統。不建立零元本金、分配或銀行交易|
|團險、眷屬保障|用 `policy_roles` 區別要保單位與成員，`member_eligibility` 定位個別憑證與適用保障期間|與身故、失能等責任組合。禁止直接拿團體保單期間取代個人資格|
|投資型保單|用 `fund_redemptions` 逐筆記成交、評價日、標的、單位及淨額|投資部位可與保證給付併存，不能將贖回淨額直接當成總保險金|
|重大疾病、住院、手術、實支實付|依給付需要選用第 4 組資料。重大疾病可只有確診，不要求住院|同一事故可多次住院，病房按期間登錄。按申請項目指定住院及收據費用行|
|車體、火災、財物損害|同一事故下按受損主體及財物分列損失。保單列明標的與他人受損財物分開記錄|按保障核損，再按自負額、限額及條款決定實賠|
|第三人責任、人傷及營業損失|同一事故可同時有法人、自然人、多個受損物及多位責任方|逐項核損並判定責任比例。人傷可引用第 4 組醫療資料，純財損不建任何醫療列|

**金額只保存在有獨立依據的層級。** 一次金是一個期次。核定額按期保存，受益人分配保存個別本金，實付金額以銀行回報為準。拒賠沒有應付期次。到期日是契約條件，應付日是履行期限，付款日是實際交易日，三者可不同。

### 業務規則與設計假設

- **BR-01　核身。** 已確認自然人與組織共用識別，同號可以並存。假設本庫只保留目前核實的身分、來源申報及覆核決定。識別制度碼由管理目錄配發，範圍涵蓋法域、核發者及種類。證號單獨或加上生日與性別都不能作唯一鍵。
- **BR-02　收件。** 已確認一份可申請多項，一次事故可有多種性質及成因。項目可重複，每項可跨事故和子案。申請角色只記在項目層。一次事故可有零至多名已辨識當事人，透過 incident_parties 及 incident_roles 記錄各方。原件申請人與事故責任方是不同事實。假設送件及項目鍵在首次匯入時固定，重送沿用原鍵。
- **BR-03　事件證據。** 每一身故查證以事故當事人及查證時間識別。功能認定和生存查核均可多次作成。前後事件關係只說明事實次序，契約因果另由裁定記錄。
- **BR-04　醫療。** 已確認一次事故可有多次住院，無須追蹤轉診流程。假設一次住院、評估、處置或收據各對應一位事故當事人。一張醫療收據限同一人同一事故，可涵蓋多次住院及門急診。量表版次只在量表內唯一，指標碼只在特定版本內有意義。數值的單位由該版指標規範決定。
- **BR-05　契約與核定。** 每一案件適用一個固定保單版本，個案可另約核賠幣別。契約內一個保障可含多種給付。申請的給付與實際受理責任可不同。同一子案限一個到期基準及一個適用成員期間，有多段資格需分案。成員憑證可跨多段期間。裁定按子案與時間防重，改判新增裁定。
- **BR-06　採信及履行。** 每次核定至多採信一份最終死亡查證及一份到期生存查核。兩位受查人應分案。成因、失能、長照、保費項目與投資成交均可多筆。單一成交限歸屬一次裁定。
- **BR-07　受益與支付。** 同一次裁定對每位權利人作一項最終資格認定。每一期對同一權利人一筆分配。已核定期款可分次撥付或合併撥付，單筆支付只有一名實收人。調整明細鍵僅在個別分配下唯一。

- **BR-08　產險。** 受損者與責任方各自使用主體鍵。每項損失只屬一位受損者，至多指定一件受損財物。同一財物可有不同權利人的損失。列明標的由保單版本下各項保障的承保關聯取得，實際保障與除外條款仍以契約核對。核損額使用案件核賠幣別。

- **BR-09　承保標的。** 每一項保障屬於一個保單版本，版內的保障項次唯一。每一標的恰有一個子型，可跨多個保障沿用。同一具名主體或財物只登錄一個相應的直接標的。責任範圍與利益參照只在所屬主體內唯一。群體規則鍵識別完整且不可變的資格定義。每一子案核定一個保障、標的與給付項目組合，同一組合可有多個子案。

- **BR-10　多來源憑據。** 每份文件、訊息或通報按來源及版次獨立登錄。每筆查證可引用多份憑據，每份憑據也可支持多項事實。以下採用「來源、外部紀錄鍵、版本鍵」共同識別一份原件版本的假設，外部紀錄鍵只需在該來源內能定位文件。版本鍵只在該文件內有意義。

<a id="locking"></a>

### 通用更新鎖與業務版次

|欄位|用途|何時變更|
|---|---|---|
|lock_version|同一列的樂觀鎖，bigint 必填，預設 1|每次成功更新加一，無須也不可用它辨識歷史文件|
|evidence_records.version_ref|來源原件版本|收到更正版本時新增憑據|
|policy_versions.version_code|保單契約版次|條款或承保內容改版時另建版本|
|assessment_metrics.version_code|量表計分標準版次|量表規則改版時登錄新版指標|

**按寫入方式配置。** 以下列出可更新表。完整 78 張表各自的寫入規則見第 3 節。

|方式|適用對象|資料庫與寫入端的責任|
|---|---|---|
|可更新，21 表|parties、persons、evidence_sources、evidence_types、claim_submissions、submission_items、incidents、incident_parties、inpatient_stays、ward_segments、procedures、assessments、assessment_results、medical_receipts、receipt_lines、risk_objects、policy_claims、subclaims、benefit_due_events、member_eligibility、losses|逐列加 lock_version。資料庫檢查初值及遞增值並禁止直接刪除。寫入端比對原版次、禁止修改識別鍵，結案後不得改寫已採信事實|
|配對增刪，12 表|以第 3 節列明的父列為準|配對禁止 UPDATE。新增或移除時，服務先以原版次更新父列，再同交易增刪配對。改掛涉及兩個父列時，依鍵排序並檢查兩者。incident_links 以 prior_id 對應的事故為管理端|
|僅新增，45 表|來源版本、查證及核定歷程、契約快照、準備金異動、已核定款項及支付等|拒絕 UPDATE 和 DELETE。改判或改版須建立新紀錄，已定案的引用集合也不得任意補掛。舊交易的更正依業務沖正或外部帳務更正程序處理|

**更新範例。** $1 為住院鍵，$2 為讀取時取得的原版次，$3 為出院日。參數需由呼叫端繫結，以下為單獨的操作範例。

```sql
update inpatient_stays
   set discharged_on = $3,
       lock_version = $2::bigint + 1
 where stay_id = $1
   and lock_version = $2::bigint
returning lock_version;
```

兩位承辦人均讀到第 4 版，第一筆成功後回傳 5。另一筆仍用 4 更新時，通常影響零列，表示版本已變或資料不存在。整筆交易須回滾，重新讀取並核對差異。若收到序列化失敗也須重新檢查，不能自行改用新版本逕行覆寫。

**邊界。** 觸發器不能識別呼叫端是否真的帶了原版次條件。若直接以資料庫現值加一且省略原版次比對，仍可能覆蓋他人更新。服務必須統一執行條件更新並驗證恰好一列，限制繞過服務的直接寫入權。多列及跨表規則仍需交易保護，配對觸發器不會自動增加父列版次。僅新增的資料如已被判定有誤，不得自行刪除重建或編造原件版本。

<a id="evidence"></a>

### 從查證結果追到多份來源

以身故為例，`death_findings` 保存一次查證的結果，`death_finding_evidence` 保存該次查證引用的各份文件，`evidence_records` 指向可回查的原件版本。關聯表同時參照當事人與查證時間，避免日後補件改寫先前查證。第 10 組列出所有憑據表與外鍵。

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

`policy_versions` → `policy_coverages` → `coverage_subjects` → `insured_subjects`。完整分圖及字典見第 9 組，子案及群體資格見第 5 組。

|同一版汽車保單的保障|承保標的|子型記錄|
|---|---|---|
|車體損失|車輛 A|PROPERTY，`subject_properties.object_id` 指向該車|
|具名駕駛傷害|駕駛 B 本人|PARTY，`subject_parties.party_id` 直接指向既有主體|
|第三人責任|公司 C 就指定車輛使用所負的法律責任|LIABILITY，`subject_liabilities` 指定 C 與責任範圍|
|乘客傷害|符合該車乘客資格條款的人|GROUP，`subject_groups.rule_ref` 指向完整條件版本|

營業中斷可另以 INTEREST 及 `subject_interests` 表達公司 C 某營業場所的收益利益。C 的直接標的、法律責任及經濟利益使用不同標的鍵。要保人、受益人及代理人等契約或支付角色本身不會建立承保關係。人身保障仍須依商品條款核對自然人資格。

**從申請到核定。** 一份申請涉及車體和第三人責任時，可在同一案件建立兩個子案。每個子案直接填一組 `(coverage_id, subject_id)`，由複合外鍵對應承保清單。第三人受損財物仍由 `losses.object_id` 記錄，無須把受損物掛入責任保障。多個受損物可以在同一責任子案分項定損。若同一請求涉及多個須分別審定的標的，用 `item_subclaims` 連至多個子案。合併限額與自負額仍須按條款共用，不可因拆案重複計算。

**未具名群體。** 承保時只記規則，無須虛構乘客或預建全員名冊。受理後透過 `member_eligibility.party_id` 指定實際成員，證明由 `member_eligibility_evidence` 逐份關聯。按事件核對者可不填加退保日，按期間核對者必須提供生效日。同一群體不同成員分案。具名成員直接引用 PARTY 標的。

### 收據如何定位住院

`medical_receipts.receipt_ref` → `receipt_lines(receipt_ref, line_no)` → `inpatient_stays.stay_id`。由住院取得入出院日及院所。申請用 `item_receipt_lines` 引用原件行號。住院日額即使沒有收據，仍可用 `item_stays` 指定住院。禁止只靠同事故、同院或日期相近推定收據歸屬。

|收據費用情境|stay_id|unlinked_care_code|處理|
|---|---|---|---|
|住院已核對|指定住院鍵|空|由外鍵找到實際住院|
|原件標為住院但尚未配對|空|INPATIENT|保留原意，補齊住院鍵時同時清空代碼|
|門診或急診|空|OUTPATIENT 或 EMERGENCY|急診後住院時兩筆費用分開|
|已證實為其他非住院|空|OTHER|不當作未辨識|
|資料不足|空|空|待補證，不能當作非住院|

每行至多連一次住院。原件單行若合併多次住院且無法拆分，須先取得分項證據，禁止把整筆金額複製到每次住院。只有表頭時可先登錄，分類待補。單純一筆總費用有足夠證據時可用一行登錄。

**檢視表 v_receipt_care** 每張醫療收據一列，以下均為查詢輸出。

|欄位|型別|用途與必要性|
|---|---|---|
|receipt_ref|text|定位原收據|
|care_scope|text|INPATIENT、NON_INPATIENT、MIXED、UNKNOWN，辨別純住院、純非住院、兩者兼有及待查。已有兩類證據即為混合，其餘有未知行則待查|
|stay_count|bigint|不同已連住院數，避免把同次住院的多筆費用重複計數|
|unresolved_lines|bigint|未分類或待配對住院的行數。空收據為零行且分類未知|
|mismatched_lines|bigint|收據與住院的事故當事人不符的行數，供追查錯配|

### 事故、主體與財物

`incidents` 僅保存事故鍵與日期。`incident_parties.party_id` 參照 `parties.party_id`，允許個人和組織同時參與。醫療、身故與失能引用 `incident_party_id` 來識別事件中的特定人。生存查核以同名 `party_id` 參照自然人子表。契約到期對象則參照通用主體。車、建物及貨物在 `risk_objects`，不可編成虛構法人。

例如公司甲的車撞壞公司乙的倉庫並造成一人受傷。事故一列，兩家公司與傷者各一列事故當事人，另記所涉駕駛。車與倉庫各有一筆財物。車損、倉庫受損、人傷各建一筆損失。第三人倉庫無須列入甲的承保清單。只有傷者的費用會引用醫療收據。倉庫維修發票由核損憑據回查。

### 舊版欄位的去向

下表用 v7.1 表號對照。只保留後文列出的欄位，其他欄位均不落在本庫。外部資料源為設計假設，尚未確認現有環境具備這些服務。

|舊表號|保留的事實或改由何處負責|
|---|---|
|01–11、74–79、84–91、111|保留當事人、自然人核身、識別、來源及人工覆核。多語名稱、地址、職業、關係、國籍、銀行、稅籍、證件歷史和完整候選軌跡由主檔及核身系統負責|
|12–14、80–83、92–93、109|不在理賠庫維護組織樹、職權、專業資格、院所或評鑑。必要時用人員或院所參照回查|
|15–17、29–30、113–116、129、133|保留送件、逐項申請、當事人、事件、住院、收據及分案關係。整包事件清單由項目聯集取得|
|18–28、94–97、117–120、125、127–128、130–131|保留事件、分類、成因、住院、病房、確診、處置、量表及自付費用。原始證明、修訂歷程與額外臨床描述留在文件來源|
|31–39、98–99、112、122–123|由案件參照承保版本。保留版本、角色、成員期間及成交。保額、完整計算公式及法定順位規則回查該版本。案件涵蓋的申請經子案回查|
|40–56、108、110、121、124、126、132|保留責任、核定依據、失能等級、身故及生存證據、豁免與成交。等待期、停計、手術分級計算與派工軌跡回查來源|
|57–66、100–106|保留受益資格、已排定期次、生存複查、分配與加減款。稅率、抵銷及利息試算、付款授權由來源保存。終身年金依各期條件建列，不預建無限期次|
|67–72|保留準備金異動、實際撥款和沖銷關係。銀行帳號、批次、匯兌憑據及總帳分錄留在支付與會計來源|
|73、107|移轉對照由匯入程序持有，不建通用實體對照表|

**待確認的邊界。** 來源系統須能按鍵回查有效版本、原始證明、授權及計算依據。若無可永久回查的來源，本版無法獨立重現完整核賠、稅務與支付歷程。上線前須先確認保存責任，舊庫及原始文件不可因本次設計刪減而清除。

<a id="erd"></a>

## 2. 關係圖

分圖共用同名實體。圖示的是資料庫允許的基數，跨圖父表欄位見各自分圖。實線表示外鍵屬於子表主鍵，虛線表示獨立識別。UK 群組以欄位字典為準。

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
  identity_evidence {
    uuid identity_entry_id PK
    uuid evidence_id FK, UK
    integer entry_no UK
    text party_kind
    text identifier_scheme
    text identifier_value
    date birth_date
    text gender_code
  }
  identity_reviews {
    uuid identity_entry_id PK, FK
    timestamptz reviewed_at PK
    uuid party_id FK
    text reviewer_ref
    text reason
  }
  parties ||--o| persons : party_id
  parties ||--o{ party_identifiers : party_id
  evidence_records ||..o{ identity_evidence : evidence_id
  identity_evidence ||--o{ identity_reviews : identity_entry_id
  parties |o..o{ identity_reviews : party_id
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
    date occurred_on
    bigint lock_version
  }
  incident_parties {
    uuid incident_party_id PK
    uuid incident_id FK, UK
    uuid party_id FK, UK
    bigint lock_version
  }
  incident_roles {
    uuid incident_party_id PK, FK
    text role_code PK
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
  incidents ||..o{ incident_parties : incident_id
  parties ||..o{ incident_parties : party_id
  incident_parties ||--o{ incident_roles : incident_party_id
  incidents ||--o{ incident_categories : incident_id
  incidents ||--o{ incident_causes : incident_id
  submission_items ||--o{ item_incidents : item_id
  incidents ||--o{ item_incidents : incident_id
```

### 3　身故、失能、長照與生存

```mermaid
erDiagram
  direction TB
  death_findings {
    uuid incident_party_id PK, FK
    timestamptz checked_at PK
    text finding_code
  }
  incident_links {
    uuid prior_id PK, FK
    uuid subsequent_id PK, FK
  }
  functional_findings {
    uuid finding_id PK
    uuid incident_party_id FK
    text criterion_ref
    text result_code
    date effective_on
  }
  survival_checks {
    uuid check_id PK
    uuid party_id FK
    date as_of_date
    text result_code
  }
  incident_parties ||--o{ death_findings : incident_party_id
  incidents ||--o{ incident_links : prior_id
  incidents ||--o{ incident_links : subsequent_id
  incident_parties ||..o{ functional_findings : incident_party_id
  persons ||..o{ survival_checks : party_id
```

### 4　醫療與臨床證據

```mermaid
erDiagram
  direction TB
  inpatient_stays {
    uuid stay_id PK
    uuid incident_party_id FK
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
    uuid incident_party_id PK, FK
    text diagnosis_code PK
    date confirmed_on PK
  }
  procedures {
    uuid procedure_id PK
    uuid incident_party_id FK
    text procedure_code
    date performed_on
    bigint lock_version
  }
  assessments {
    uuid assessment_id PK
    uuid incident_party_id FK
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
    uuid incident_party_id FK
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
  incident_parties ||..o{ inpatient_stays : incident_party_id
  inpatient_stays ||--o{ ward_segments : stay_id
  submission_items ||--o{ item_stays : item_id
  inpatient_stays ||--o{ item_stays : stay_id
  incident_parties ||--o{ diagnoses : incident_party_id
  incident_parties ||..o{ procedures : incident_party_id
  incident_parties ||..o{ assessments : incident_party_id
  assessments ||--o{ assessment_results : assessment_id
  assessment_metrics ||--o{ assessment_results : instrument_code_version_code_metric_code
  incident_parties ||..o{ medical_receipts : incident_party_id
  medical_receipts ||--o{ receipt_lines : receipt_ref
  inpatient_stays |o..o{ receipt_lines : stay_id
  submission_items ||--o{ item_receipt_lines : item_id
  receipt_lines ||--o{ item_receipt_lines : receipt_ref_line_no
```

### 5　契約、團體資格與核定

```mermaid
erDiagram
  direction TB
  policy_versions {
    text policy_version_ref PK
    text policy_ref UK
    text version_code UK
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
    uuid subject_id FK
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
    uuid party_id FK
    bigint lock_version
  }
  member_eligibility {
    uuid subclaim_id PK, FK
    uuid party_id FK
    date covered_from
    date covered_until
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
  policy_versions ||--o{ policy_roles : policy_version_ref
  parties ||--o{ policy_roles : party_id
  policy_versions ||..o{ policy_claims : policy_version_ref
  policy_claims ||..o{ subclaims : claim_id
  coverage_subjects ||..o{ subclaims : coverage_id_subject_id
  submission_items ||--o{ item_subclaims : item_id
  subclaims ||--o{ item_subclaims : subclaim_id
  subclaims ||--o| benefit_due_events : subclaim_id
  parties ||..o{ benefit_due_events : party_id
  subclaims ||--o| member_eligibility : subclaim_id
  parties ||..o{ member_eligibility : party_id
  subclaims ||..o{ decisions : subclaim_id
  subclaims ||..o{ reserve_movements : subclaim_id
```

### 6　各項核定依據、豁免與投資給付

```mermaid
erDiagram
  direction TB
  decision_deaths {
    uuid decision_id PK, FK
    uuid incident_party_id FK
    timestamptz checked_at FK
  }
  decision_causes {
    uuid decision_id PK, FK
    uuid incident_id PK, FK
    text cause_code PK, FK
    text finding_code
  }
  decision_findings {
    uuid decision_id PK, FK
    uuid finding_id PK, FK
    text basis_role
  }
  decision_survival {
    uuid decision_id PK, FK
    uuid check_id FK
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
  decisions ||--o| decision_deaths : decision_id
  death_findings ||..o{ decision_deaths : incident_party_id_checked_at
  decisions ||--o{ decision_causes : decision_id
  incident_causes ||--o{ decision_causes : incident_id_cause_code
  decisions ||--o{ decision_findings : decision_id
  functional_findings ||--o{ decision_findings : finding_id
  decisions ||--o| decision_survival : decision_id
  survival_checks ||..o{ decision_survival : check_id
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
  installment_survival {
    uuid installment_id PK, FK
    uuid check_id PK, FK
  }
  installment_findings {
    uuid installment_id PK, FK
    uuid finding_id PK, FK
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
  benefit_installments ||--o{ installment_survival : installment_id
  survival_checks ||--o{ installment_survival : check_id
  benefit_installments ||--o{ installment_findings : installment_id
  functional_findings ||--o{ installment_findings : finding_id
  benefit_installments ||..o{ allocations : installment_id
  parties ||..o{ allocations : beneficiary_id
  allocations ||--o{ adjustments : allocation_id
  parties ||..o{ payouts : payee_id
  payouts ||--o{ payout_lines : payment_ref
  allocations ||--o{ payout_lines : allocation_id
```

### 8　產險損失與責任

```mermaid
erDiagram
  direction TB
  losses {
    uuid loss_id PK
    uuid incident_party_id FK
    uuid object_id FK
    text loss_kind
    bigint lock_version
  }
  item_losses {
    uuid item_id PK, FK
    uuid loss_id PK, FK
  }
  decision_losses {
    uuid decision_id PK, FK
    uuid loss_id PK, FK
    numeric assessed_amount
  }
  liability_shares {
    uuid decision_id PK, FK
    uuid loss_id PK, FK
    uuid party_id PK, FK
    numeric share_ratio
  }
  incident_parties ||..o{ losses : incident_party_id
  risk_objects |o..o{ losses : object_id
  submission_items ||--o{ item_losses : item_id
  losses ||--o{ item_losses : loss_id
  decisions ||--o{ decision_losses : decision_id
  losses ||--o{ decision_losses : loss_id
  parties ||--o{ liability_shares : party_id
  decision_losses ||--o{ liability_shares : decision_id_loss_id
```

### 9　保障與承保標的

```mermaid
erDiagram
  direction TB
  risk_objects {
    uuid object_id PK
    text object_kind UK
    text object_ref UK
    bigint lock_version
  }
  insured_subjects {
    uuid subject_id PK
    text subject_type
  }
  subject_parties {
    uuid subject_id PK, FK
    uuid party_id FK, UK
  }
  subject_properties {
    uuid subject_id PK, FK
    uuid object_id FK, UK
  }
  subject_liabilities {
    uuid subject_id PK, FK
    uuid party_id FK, UK
    text scope_ref UK
  }
  subject_interests {
    uuid subject_id PK, FK
    uuid party_id FK, UK
    text interest_ref UK
  }
  subject_groups {
    uuid subject_id PK, FK
    text rule_ref UK
  }
  policy_coverages {
    uuid coverage_id PK
    text policy_version_ref FK, UK
    text coverage_ref UK
  }
  coverage_subjects {
    uuid coverage_id PK, FK
    uuid subject_id PK, FK
  }
  insured_subjects ||--o| subject_parties : subject_id
  parties ||..o| subject_parties : party_id
  insured_subjects ||--o| subject_properties : subject_id
  risk_objects ||..o| subject_properties : object_id
  insured_subjects ||--o| subject_liabilities : subject_id
  parties ||..o{ subject_liabilities : party_id
  insured_subjects ||--o| subject_interests : subject_id
  parties ||..o{ subject_interests : party_id
  insured_subjects ||--o| subject_groups : subject_id
  policy_versions ||..o{ policy_coverages : policy_version_ref
  policy_coverages ||--o{ coverage_subjects : coverage_id
  insured_subjects ||--o{ coverage_subjects : subject_id
```

### 10　來源憑據與引用關係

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
  identity_review_evidence {
    uuid identity_entry_id PK, FK
    timestamptz reviewed_at PK, FK
    uuid evidence_id PK, FK
  }
  item_evidence {
    uuid item_id PK, FK
    uuid evidence_id PK, FK
  }
  death_finding_evidence {
    uuid incident_party_id PK, FK
    timestamptz checked_at PK, FK
    uuid evidence_id PK, FK
  }
  functional_finding_evidence {
    uuid finding_id PK, FK
    uuid evidence_id PK, FK
  }
  survival_check_evidence {
    uuid check_id PK, FK
    uuid evidence_id PK, FK
  }
  diagnosis_evidence {
    uuid incident_party_id PK, FK
    text diagnosis_code PK, FK
    date confirmed_on PK, FK
    uuid evidence_id PK, FK
  }
  member_eligibility_evidence {
    uuid subclaim_id PK, FK
    uuid evidence_id PK, FK
  }
  beneficiary_finding_evidence {
    uuid decision_id PK, FK
    uuid beneficiary_id PK, FK
    uuid evidence_id PK, FK
  }
  loss_assessment_evidence {
    uuid decision_id PK, FK
    uuid loss_id PK, FK
    uuid evidence_id PK, FK
  }
  decision_evidence {
    uuid decision_id PK, FK
    uuid evidence_id PK, FK
  }
  evidence_sources ||..o{ evidence_records : source_code
  evidence_types ||..o{ evidence_records : type_code
  parties |o..o{ evidence_records : issuer_party_id
  evidence_records ||--o{ identity_review_evidence : evidence_id
  identity_reviews ||--o{ identity_review_evidence : identity_entry_id_reviewed_at
  submission_items ||--o{ item_evidence : item_id
  evidence_records ||--o{ item_evidence : evidence_id
  evidence_records ||--o{ death_finding_evidence : evidence_id
  death_findings ||--o{ death_finding_evidence : incident_party_id_checked_at
  functional_findings ||--o{ functional_finding_evidence : finding_id
  evidence_records ||--o{ functional_finding_evidence : evidence_id
  survival_checks ||--o{ survival_check_evidence : check_id
  evidence_records ||--o{ survival_check_evidence : evidence_id
  evidence_records ||--o{ diagnosis_evidence : evidence_id
  diagnoses ||--o{ diagnosis_evidence : incident_party_id_diagnosis_code_confirmed_on
  member_eligibility ||--o{ member_eligibility_evidence : subclaim_id
  evidence_records ||--o{ member_eligibility_evidence : evidence_id
  evidence_records ||--o{ beneficiary_finding_evidence : evidence_id
  beneficiary_findings ||--o{ beneficiary_finding_evidence : decision_id_beneficiary_id
  evidence_records ||--o{ loss_assessment_evidence : evidence_id
  decision_losses ||--o{ loss_assessment_evidence : decision_id_loss_id
  decisions ||--o{ decision_evidence : decision_id
  evidence_records ||--o{ decision_evidence : evidence_id
```

<a id="fields"></a>

## 3. 欄位字典

每個表名後說明一列代表的事實。必填表示 NOT NULL。PK 為主鍵，UK 為另一組候選鍵，FK 的完整對應列在各表下。事件允許重複發生時保留獨立鍵，僅表示配對時直接用組合鍵。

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

#### `identity_evidence`　一份待歸戶的來源身分記載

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

#### `identity_reviews`　對一筆來源所作的一次人工決定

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

#### `incidents`　一次可涉及多人及多項財物的事故

可更新，須比對更新鎖版次。PK `(incident_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_id` PK | `uuid` | 是 | 事故鍵 | 同日同地仍可發生不同事故 |
| `occurred_on` | `date` | 是 | 事件發生日 | 判斷適用的承保期間 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次可涉及多人及多項財物的事故，避免以舊資料覆蓋新值 |

#### `incident_parties`　一個主體參與一次事故

可更新，須比對更新鎖版次。PK `(incident_party_id)`　UK `(incident_id, party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK | `uuid` | 是 | 事故當事人鍵 | 讓醫療、身故及損失精確指向事件內的特定主體 |
| `incident_id` FK UK | `uuid` | 是 | 事故鍵 | 同一次事故可涉及多位當事人 |
| `party_id` FK UK | `uuid` | 是 | 主體鍵 | 允許自然人及組織以同一鍵參與 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一個主體參與一次事故，避免以舊資料覆蓋新值 |

- `(incident_id)` → `incidents(incident_id)`
- `(party_id)` → `parties(party_id)`

#### `incident_roles`　一名事故當事人所具的一項角色

配對增刪，父列更新鎖取自 `incident_parties`。PK `(incident_party_id, role_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 事故當事人鍵 | 限定角色所屬的事故及主體 |
| `role_code` PK | `text` | 是 | 事故角色 | 區分車主、駕駛、受害人、責任方及其他身分 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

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

#### `death_findings`　一次死亡事件的一次查證

僅新增，保留原紀錄。PK `(incident_party_id, checked_at)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 身故當事人 | 定位特定死者及其死亡事件 |
| `checked_at` PK | `timestamptz` | 是 | 查證時點 | 區分通報、確認及日後撤銷 |
| `finding_code` | `text` | 是 | 查證結果 | 分辨未確認、死亡證明、宣告死亡與撤銷 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

#### `incident_links`　一個先行事件與後續事件的事實關係

配對增刪，父列更新鎖取自 `incidents`。PK `(prior_id, subsequent_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `prior_id` PK FK | `uuid` | 是 | 先行事件 | 定位原傷害或失蹤事件 |
| `subsequent_id` PK FK | `uuid` | 是 | 後續事件 | 連到後續失能或身故 |

- `(prior_id)` → `incidents(incident_id)`
- `(subsequent_id)` → `incidents(incident_id)`

#### `functional_findings`　一次失能或照護狀態的事實認定

僅新增，保留原紀錄。PK `(finding_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `finding_id` PK | `uuid` | 是 | 認定鍵 | 同一事件可多次複查或按多項標準判定 |
| `incident_party_id` FK | `uuid` | 是 | 事件鍵 | 取得失能或照護對象 |
| `criterion_ref` | `text` | 是 | 版本化判準 | 區分失能項別、工作能力與照護條件 |
| `result_code` | `text` | 是 | 認定結果 | 記錄等級或是否符合該判準 |
| `effective_on` | `date` | 是 | 狀態生效日 | 界定失能固定或照護起算時點 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

#### `survival_checks`　一人於一個基準日的一次生存查核

僅新增，保留原紀錄。PK `(check_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `check_id` PK | `uuid` | 是 | 查核鍵 | 同日可有多份查證與更正 |
| `party_id` FK | `uuid` | 是 | 查核對象 | 區分被保險人與年金受領人 |
| `as_of_date` | `date` | 是 | 生存基準日 | 核對滿期、生存金或年金到期條件 |
| `result_code` | `text` | 是 | 查核結論 | 未能證實時禁止視為生存 |

- `(party_id)` → `persons(party_id)`

### 4　醫療與臨床證據

#### `inpatient_stays`　一次實際入院

可更新，須比對更新鎖版次。PK `(stay_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `stay_id` PK | `uuid` | 是 | 住院鍵 | 區分同一事故的多次住院 |
| `incident_party_id` FK | `uuid` | 是 | 事故鍵 | 定位該次住院的原因事件 |
| `facility_ref` | `text` | 否 | 院所參照 | 需核實院所資格時連到院所名錄 |
| `admitted_on` | `date` | 是 | 入院日 | 判斷起算日 |
| `discharged_on` | `date` | 否 | 出院日 | 計算已結束的期間，在院或待證時留空 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次實際入院，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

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

僅新增，保留原紀錄。PK `(incident_party_id, diagnosis_code, confirmed_on)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 事故鍵 | 指明診斷屬於哪一事件 |
| `diagnosis_code` PK | `text` | 是 | 診斷碼 | 對照條款承保疾病 |
| `confirmed_on` PK | `date` | 是 | 確診日 | 核對等待期及判定首次確診 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

#### `procedures`　一次實際處置或手術

可更新，須比對更新鎖版次。PK `(procedure_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `procedure_id` PK | `uuid` | 是 | 處置鍵 | 同日同術式可重複實施 |
| `incident_party_id` FK | `uuid` | 是 | 事故鍵 | 連到受術者及事件 |
| `procedure_code` | `text` | 是 | 處置碼 | 查對適用手術給付 |
| `performed_on` | `date` | 是 | 實施日 | 判斷保障期間及同日給付限制 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次實際處置或手術，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

#### `assessments`　一次臨床評估

可更新，須比對更新鎖版次。PK `(assessment_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `assessment_id` PK | `uuid` | 是 | 評估鍵 | 同日重測仍需區別 |
| `incident_party_id` FK | `uuid` | 是 | 事故鍵 | 確認被評估人及事件 |
| `assessed_on` | `date` | 是 | 評估日 | 判斷結果適用時點 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一次臨床評估，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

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
| `incident_party_id` FK | `uuid` | 是 | 事故鍵 | 驗證費用屬於哪次事故 |
| `currency_code` | `text` | 是 | 收據幣別 | 界定原始費用的貨幣 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一張醫療費用憑證，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`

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

### 5　契約、團體資格與核定

#### `policy_versions`　一張保單的一個承保版本

僅新增，保留原紀錄。PK `(policy_version_ref)`　UK `(policy_ref, version_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `policy_version_ref` PK | `text` | 是 | 版本鍵 | 使不同案件可引用相同的歷史條款 |
| `policy_ref` UK | `text` | 是 | 保單識別 | 跨版次查詢同一契約的歷次給付 |
| `version_code` UK | `text` | 是 | 版次 | 辨識同張保單的異動先後及來源版號 |

#### `policy_roles`　一個保單版本下的一個關係人角色

僅新增，保留原紀錄。PK `(policy_version_ref, party_id, role_code)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `policy_version_ref` PK FK | `text` | 是 | 版本鍵 | 保留當時的契約關係 |
| `party_id` PK FK | `uuid` | 是 | 關係人 | 辨識要保人、被保人或團體成員 |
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
| `coverage_id` FK | `uuid` | 是 | 適用保障 | 與標的鍵合併參照保障承保清單 |
| `subject_id` FK | `uuid` | 是 | 適用標的 | 同一保障內定位本次請求審理的標的 |
| `benefit_code` | `text` | 是 | 受理給付項目 | 同一保障可含多種責任，依約自動到期也能指定項目 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一案中一個可獨立核定的給付責任，避免以舊資料覆蓋新值 |

- `(claim_id)` → `policy_claims(claim_id)`
- `(coverage_id, subject_id)` → `coverage_subjects(coverage_id, subject_id)`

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
| `party_id` FK | `uuid` | 是 | 契約對象 | 確定到期條件應查核的人 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一個子案依約到期的給付基準，避免以舊資料覆蓋新值 |

- `(subclaim_id)` → `subclaims(subclaim_id)`
- `(party_id)` → `parties(party_id)`

#### `member_eligibility`　一個群體子案實際查核的成員資格

可更新，須比對更新鎖版次。PK `(subclaim_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subclaim_id` PK FK | `uuid` | 是 | 子案鍵 | 限定所適用的契約與保障 |
| `party_id` FK | `uuid` | 是 | 實際成員 | 從未具名群體定位本次受查者 |
| `covered_from` | `date` | 否 | 加保生效日 | 按期間判斷時提供，按事件判斷可空 |
| `covered_until` | `date` | 否 | 退保生效日 | 限制保障終點，尚未退保可空 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一個群體子案實際查核的成員資格，避免以舊資料覆蓋新值 |

- `(subclaim_id)` → `subclaims(subclaim_id)`
- `(party_id)` → `parties(party_id)`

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

#### `decision_deaths`　一次裁定採用的特定身故查證版本

僅新增，保留原紀錄。PK `(decision_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 保留當次身故金裁定依據 |
| `incident_party_id` FK | `uuid` | 是 | 身故當事人 | 同一事故分開核定各人的身故 |
| `checked_at` FK | `timestamptz` | 是 | 查證時點 | 鎖定所採用的查證結論 |

- `(decision_id)` → `decisions(decision_id)`
- `(incident_party_id, checked_at)` → `death_findings(incident_party_id, checked_at)`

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

#### `decision_findings`　一次核定採用的一項失能或長照認定

僅新增，保留原紀錄。PK `(decision_id, finding_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 保留當次適用的判斷版本 |
| `finding_id` PK FK | `uuid` | 是 | 認定鍵 | 區分前次失能與此次加重 |
| `basis_role` | `text` | 是 | 採用方式 | 標明本次依據或既往扣除基準 |

- `(decision_id)` → `decisions(decision_id)`
- `(finding_id)` → `functional_findings(finding_id)`

#### `decision_survival`　一次核定採用的生存查核

僅新增，保留原紀錄。PK `(decision_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 保留核准或拒賠時的生存依據 |
| `check_id` FK | `uuid` | 是 | 查核鍵 | 多次查核只引用本次採信的紀錄 |

- `(decision_id)` → `decisions(decision_id)`
- `(check_id)` → `survival_checks(check_id)`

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

#### `installment_survival`　一期付款採用的生存證明

僅新增，保留原紀錄。PK `(installment_id, check_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `installment_id` PK FK | `uuid` | 是 | 應付鍵 | 界定查證適用期次 |
| `check_id` PK FK | `uuid` | 是 | 生存查核 | 按期確認生存年金受領資格 |

- `(installment_id)` → `benefit_installments(installment_id)`
- `(check_id)` → `survival_checks(check_id)`

#### `installment_findings`　一期付款採用的持續失能或長照認定

僅新增，保留原紀錄。PK `(installment_id, finding_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `installment_id` PK FK | `uuid` | 是 | 應付鍵 | 定位當期查驗結果 |
| `finding_id` PK FK | `uuid` | 是 | 功能認定 | 支持多項照護或工作能力查驗 |

- `(installment_id)` → `benefit_installments(installment_id)`
- `(finding_id)` → `functional_findings(finding_id)`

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

### 8　產險損失與責任

#### `losses`　一名事故當事人主張的一項損失

可更新，須比對更新鎖版次。PK `(loss_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `loss_id` PK | `uuid` | 是 | 損失鍵 | 同人同物同類損失可分多項查勘 |
| `incident_party_id` FK | `uuid` | 是 | 受損當事人 | 串聯同次事故的自然人或組織 |
| `object_id` FK | `uuid` | 否 | 受損財物 | 財損必填，人傷或純經濟損失可無實體標的 |
| `loss_kind` | `text` | 是 | 損失種類 | 區分財物損害、人傷與其他經濟損失 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一名事故當事人主張的一項損失，避免以舊資料覆蓋新值 |

- `(incident_party_id)` → `incident_parties(incident_party_id)`
- `(object_id)` → `risk_objects(object_id)`

#### `item_losses`　一項給付請求涉及的一項損失

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, loss_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 項目鍵 | 同份送件可分人傷及財損提出 |
| `loss_id` PK FK | `uuid` | 是 | 損失鍵 | 同一損失可涉及多種保障 |

- `(item_id)` → `submission_items(item_id)`
- `(loss_id)` → `losses(loss_id)`

#### `decision_losses`　一次核定對一項損失的定損

僅新增，保留原紀錄。PK `(decision_id, loss_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 區分不同保障與改判版本 |
| `loss_id` PK FK | `uuid` | 是 | 損失鍵 | 將核損結果精確指回受損主體與標的 |
| `assessed_amount` | `numeric(22,4)` | 是 | 核損額 | 保留扣除自負額或責任分攤前的核賠幣損失 |

- `(decision_id)` → `decisions(decision_id)`
- `(loss_id)` → `losses(loss_id)`

#### `liability_shares`　一次定損對一位責任方的認定

僅新增，保留原紀錄。PK `(decision_id, loss_id, party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 對應該次裁決 |
| `loss_id` PK FK | `uuid` | 是 | 損失鍵 | 各項損失的責任分攤可能不同 |
| `party_id` PK FK | `uuid` | 是 | 責任方 | 可為自然人或組織 |
| `share_ratio` | `numeric(16,6)` | 是 | 認定責任比例 | 記錄分攤依據，無法由賠款倒推 |

- `(party_id)` → `parties(party_id)`
- `(decision_id, loss_id)` → `decision_losses(decision_id, loss_id)`

### 9　保障與承保標的

#### `risk_objects`　一件可識別的實體財物

可更新，須比對更新鎖版次。PK `(object_id)`　UK `(object_kind, object_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `object_id` PK | `uuid` | 是 | 財物鍵 | 同一標的可跨保單或事故追蹤 |
| `object_kind` UK | `text` | 是 | 財物類別 | 辨別車輛、建物、設備與貨物等 |
| `object_ref` UK | `text` | 是 | 類別內的財物識別 | 以穩定來源鍵辨識不同物件 |
| `lock_version` | `bigint` | 是 | 更新鎖版次，初值 1 | 偵測其他交易已修改一件可識別的實體財物，避免以舊資料覆蓋新值 |

#### `insured_subjects`　一個可被多項保障引用的承保標的

僅新增，保留原紀錄。PK `(subject_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK | `uuid` | 是 | 標的鍵 | 統一識別人、財物、責任、利益或群體 |
| `subject_type` | `text` | 是 | 標的類別 | 指定唯一適用的子型並檢查歸屬 |

#### `subject_parties`　一個以具名主體為對象的標的

僅新增，保留原紀錄。PK `(subject_id)`　UK `(party_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 讓保障指向該具名主體 |
| `party_id` FK UK | `uuid` | 是 | 主體鍵 | 直接沿用既有自然人或組織，不複製身分 |

- `(subject_id)` → `insured_subjects(subject_id)`
- `(party_id)` → `parties(party_id)`

#### `subject_properties`　一個實體財物標的

僅新增，保留原紀錄。PK `(subject_id)`　UK `(object_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 為承保財物提供共用參照 |
| `object_id` FK UK | `uuid` | 是 | 財物鍵 | 核對列明車輛、房屋或設備 |

- `(subject_id)` → `insured_subjects(subject_id)`
- `(object_id)` → `risk_objects(object_id)`

#### `subject_liabilities`　一方在特定範圍內的法律責任

僅新增，保留原紀錄。PK `(subject_id)`　UK `(party_id, scope_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 將責任與受損物分開 |
| `party_id` FK UK | `uuid` | 是 | 責任主體 | 指出法律責任歸屬的自然人或組織 |
| `scope_ref` UK | `text` | 是 | 責任範圍參照 | 區分同一方不同場所、車輛或活動的責任 |

- `(subject_id)` → `insured_subjects(subject_id)`
- `(party_id)` → `parties(party_id)`

#### `subject_interests`　一方持有的一項經濟利益

僅新增，保留原紀錄。PK `(subject_id)`　UK `(party_id, interest_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 辨識可獨立承保的利益 |
| `party_id` FK UK | `uuid` | 是 | 利益持有人 | 辨認利益歸屬 |
| `interest_ref` UK | `text` | 是 | 利益參照 | 區分同一持有人的不同營業利益 |

- `(subject_id)` → `insured_subjects(subject_id)`
- `(party_id)` → `parties(party_id)`

#### `subject_groups`　一組以資格條件界定的未具名標的

僅新增，保留原紀錄。PK `(subject_id)`　UK `(rule_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 承保時無須預建成員名單 |
| `rule_ref` UK | `text` | 是 | 資格規則版本鍵 | 回查適用的乘客、員工或眷屬定義 |

- `(subject_id)` → `insured_subjects(subject_id)`

#### `policy_coverages`　特定保單版本內的一項保障

僅新增，保留原紀錄。PK `(coverage_id)`　UK `(policy_version_ref, coverage_ref)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK | `uuid` | 是 | 保障鍵 | 給各版保障獨立識別以防跨版誤掛 |
| `policy_version_ref` FK UK | `text` | 是 | 契約版本 | 鎖定適用的保障內容 |
| `coverage_ref` UK | `text` | 是 | 版內保障項次 | 同一商品在同版可重複投保，按契約明細區分 |

- `(policy_version_ref)` → `policy_versions(policy_version_ref)`

#### `coverage_subjects`　某項保障承保的一個標的

僅新增，保留原紀錄。PK `(coverage_id, subject_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `coverage_id` PK FK | `uuid` | 是 | 保障鍵 | 同一標的可適用多個保障 |
| `subject_id` PK FK | `uuid` | 是 | 標的鍵 | 同一保障可同時承保多個標的 |

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(subject_id)` → `insured_subjects(subject_id)`

### 10　來源憑據與引用關係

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

#### `identity_review_evidence`　一筆核身覆核引用的一份憑據

僅新增，保留原紀錄。PK `(identity_entry_id, reviewed_at, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `identity_entry_id` PK FK | `uuid` | 是 | 身分記載鍵 | 辨認批次通報中的受查項目 |
| `reviewed_at` PK FK | `timestamptz` | 是 | 裁定時間 | 區分初核與後續改判所見的資料 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 審查時額外查閱的身分證明 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(identity_entry_id, reviewed_at)` → `identity_reviews(identity_entry_id, reviewed_at)`

#### `item_evidence`　一筆申請項目引用的一份憑據

配對增刪，父列更新鎖取自 `submission_items`。PK `(item_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `item_id` PK FK | `uuid` | 是 | 申請項目鍵 | 同份送件中只有部分項目可能附有此件 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 申請人檢附的原件 |

- `(item_id)` → `submission_items(item_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

#### `death_finding_evidence`　一筆身故查證引用的一份憑據

僅新增，保留原紀錄。PK `(incident_party_id, checked_at, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 身故當事人 | 避免將同一事故不同人的文件混用 |
| `checked_at` PK FK | `timestamptz` | 是 | 查證時點 | 隔離初次通報與後續確認所採用的版本 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 當次查證實際引用的證明或通報 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(incident_party_id, checked_at)` → `death_findings(incident_party_id, checked_at)`

#### `functional_finding_evidence`　一筆功能認定引用的一份憑據

僅新增，保留原紀錄。PK `(finding_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `finding_id` PK FK | `uuid` | 是 | 認定鍵 | 分開保存各次複評的採信依據 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 判定失能或照護狀態的依據 |

- `(finding_id)` → `functional_findings(finding_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

#### `survival_check_evidence`　一筆生存查核引用的一份憑據

僅新增，保留原紀錄。PK `(check_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `check_id` PK FK | `uuid` | 是 | 查核鍵 | 區別不同期次採用的生存證明 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 認定生存狀態的憑據 |

- `(check_id)` → `survival_checks(check_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

#### `diagnosis_evidence`　一筆確診紀錄引用的一份憑據

僅新增，保留原紀錄。PK `(incident_party_id, diagnosis_code, confirmed_on, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `incident_party_id` PK FK | `uuid` | 是 | 事故當事人鍵 | 同一事件可能有多名傷者 |
| `diagnosis_code` PK FK | `text` | 是 | 診斷碼 | 限定文件支持的疾病項目 |
| `confirmed_on` PK FK | `date` | 是 | 確診日 | 區分同一疾病不同日期的診斷 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 支持該項確診的診斷書或檢驗報告 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(incident_party_id, diagnosis_code, confirmed_on)` → `diagnoses(incident_party_id, diagnosis_code, confirmed_on)`

#### `member_eligibility_evidence`　一筆成員資格引用的一份憑據

僅新增，保留原紀錄。PK `(subclaim_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `subclaim_id` PK FK | `uuid` | 是 | 子案鍵 | 確認受查成員與適用保障 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 該成員的投保或資格證明 |

- `(subclaim_id)` → `member_eligibility(subclaim_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

#### `beneficiary_finding_evidence`　一筆權利認定引用的一份憑據

僅新增，保留原紀錄。PK `(decision_id, beneficiary_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 區分改判前後所採證明 |
| `beneficiary_id` PK FK | `uuid` | 是 | 候選權利人 | 避免在不同繼承人間錯用文件 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 該權利人的指定、身分或放棄證明 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(decision_id, beneficiary_id)` → `beneficiary_findings(decision_id, beneficiary_id)`

#### `loss_assessment_evidence`　一筆定損項目引用的一份憑據

僅新增，保留原紀錄。PK `(decision_id, loss_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 區別原核定與重估所見憑據 |
| `loss_id` PK FK | `uuid` | 是 | 損失鍵 | 區分同案不同標的之估價與照片 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 該次定損採用的查勘報告、照片或發票 |

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(decision_id, loss_id)` → `decision_losses(decision_id, loss_id)`

#### `decision_evidence`　一筆核定引用的一份憑據

僅新增，保留原紀錄。PK `(decision_id, evidence_id)`

|欄位|型別|必填|用途|刪除後失去的能力|
|---|---|---|---|---|
| `decision_id` PK FK | `uuid` | 是 | 核定鍵 | 留存特定核定版本直接引用的證明 |
| `evidence_id` PK FK | `uuid` | 是 | 憑據鍵 | 裁定直接援引的其他憑據 |

- `(decision_id)` → `decisions(decision_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`


<a id="fd"></a>

## 4. 正規化檢查

按 BR-01 至 BR-10，表內每一候選鍵決定全列，第一組為 PK。主屬性為各候選鍵聯集，右欄列其餘屬性。全為主屬性的配對表無額外非鍵事實。假設除鍵決定全列外，沒有未列的獨立非平凡函數相依。每格只存單一值，多筆關係各占一列。依此相依集合，非主屬性不依賴候選鍵的真子集，且每個非平凡決定項都是超鍵。通過僅指上述假設下的 1NF、2NF 與 3NF。

|表|候選鍵|由完整鍵決定的非主屬性|依據與結論|
|---|---|---|---|
| `parties` | (party_id) | party_kind, display_name, lock_version | BR-01 通過 |
| `persons` | (party_id) | birth_date, gender_code, lock_version | BR-01 通過 |
| `party_identifiers` | (party_id, identifier_scheme, identifier_value) | 全為主屬性 | BR-01 通過 |
| `identity_evidence` | (identity_entry_id)、(evidence_id, entry_no) | party_kind, identifier_scheme, identifier_value, birth_date, gender_code | BR-01 通過 |
| `identity_reviews` | (identity_entry_id, reviewed_at) | party_id, reviewer_ref, reason | BR-01 通過 |
| `claim_submissions` | (submission_id) | received_at, lock_version | BR-02 通過 |
| `submission_items` | (item_id) | submission_id, benefit_code, lock_version | BR-02 通過 |
| `item_parties` | (item_id, party_id, role_code) | 全為主屬性 | BR-02 通過 |
| `incidents` | (incident_id) | occurred_on, lock_version | BR-02 通過 |
| `incident_parties` | (incident_party_id)、(incident_id, party_id) | lock_version | BR-02 通過 |
| `incident_roles` | (incident_party_id, role_code) | 全為主屬性 | BR-02 通過 |
| `incident_categories` | (incident_id, category_code) | 全為主屬性 | BR-02 通過 |
| `incident_causes` | (incident_id, cause_code) | 全為主屬性 | BR-02 通過 |
| `item_incidents` | (item_id, incident_id) | 全為主屬性 | BR-02 通過 |
| `death_findings` | (incident_party_id, checked_at) | finding_code | BR-03 通過 |
| `incident_links` | (prior_id, subsequent_id) | 全為主屬性 | BR-03 通過 |
| `functional_findings` | (finding_id) | incident_party_id, criterion_ref, result_code, effective_on | BR-03 通過 |
| `survival_checks` | (check_id) | party_id, as_of_date, result_code | BR-03 通過 |
| `inpatient_stays` | (stay_id) | incident_party_id, facility_ref, admitted_on, discharged_on, lock_version | BR-04 通過 |
| `ward_segments` | (stay_id, started_at) | ended_at, ward_code, lock_version | BR-04 通過 |
| `item_stays` | (item_id, stay_id) | 全為主屬性 | BR-04 通過 |
| `diagnoses` | (incident_party_id, diagnosis_code, confirmed_on) | 全為主屬性 | BR-04 通過 |
| `procedures` | (procedure_id) | incident_party_id, procedure_code, performed_on, lock_version | BR-04 通過 |
| `assessments` | (assessment_id) | incident_party_id, assessed_on, lock_version | BR-04 通過 |
| `assessment_metrics` | (instrument_code, version_code, metric_code) | 全為主屬性 | BR-04 通過 |
| `assessment_results` | (assessment_id, instrument_code, version_code, metric_code) | measured_value, lock_version | BR-04 通過 |
| `medical_receipts` | (receipt_ref) | incident_party_id, currency_code, lock_version | BR-04 通過 |
| `receipt_lines` | (receipt_ref, line_no) | stay_id, unlinked_care_code, expense_code, self_paid, lock_version | BR-04 通過 |
| `item_receipt_lines` | (item_id, receipt_ref, line_no) | 全為主屬性 | BR-04 通過 |
| `policy_versions` | (policy_version_ref)、(policy_ref, version_code) | 全為主屬性 | BR-05 通過 |
| `policy_roles` | (policy_version_ref, party_id, role_code) | 全為主屬性 | BR-05 通過 |
| `policy_claims` | (claim_id) | policy_version_ref, currency_code, lock_version | BR-05 通過 |
| `subclaims` | (subclaim_id) | claim_id, coverage_id, subject_id, benefit_code, lock_version | BR-05 通過 |
| `item_subclaims` | (item_id, subclaim_id) | 全為主屬性 | BR-05 通過 |
| `benefit_due_events` | (subclaim_id) | due_on, party_id, lock_version | BR-05 通過 |
| `member_eligibility` | (subclaim_id) | party_id, covered_from, covered_until, lock_version | BR-05 通過 |
| `decisions` | (decision_id)、(subclaim_id, decided_at) | decision_code, reason, reviewer_ref | BR-05 通過 |
| `reserve_movements` | (posting_ref) | subclaim_id, posted_on, delta_amount | BR-05 通過 |
| `decision_deaths` | (decision_id) | incident_party_id, checked_at | BR-06 通過 |
| `decision_causes` | (decision_id, incident_id, cause_code) | finding_code | BR-06 通過 |
| `decision_findings` | (decision_id, finding_id) | basis_role | BR-06 通過 |
| `decision_survival` | (decision_id) | check_id | BR-06 通過 |
| `premium_waivers` | (decision_id, premium_ref, starts_on) | ends_before | BR-06 通過 |
| `fund_redemptions` | (trade_ref) | decision_id, fund_ref, valuation_on, units, proceeds | BR-06 通過 |
| `beneficiary_findings` | (decision_id, beneficiary_id) | basis_code, result_code | BR-07 通過 |
| `benefit_installments` | (installment_id)、(decision_id, installment_no) | due_on, approved_amount | BR-07 通過 |
| `installment_survival` | (installment_id, check_id) | 全為主屬性 | BR-07 通過 |
| `installment_findings` | (installment_id, finding_id) | 全為主屬性 | BR-07 通過 |
| `allocations` | (allocation_id)、(installment_id, beneficiary_id) | principal | BR-07 通過 |
| `adjustments` | (allocation_id, adjustment_ref) | adjustment_code, amount | BR-07 通過 |
| `payouts` | (payment_ref) | payee_id, paid_on, currency_code, paid_amount | BR-07 通過 |
| `payout_lines` | (payment_ref, allocation_id) | settled_amount | BR-07 通過 |
| `losses` | (loss_id) | incident_party_id, object_id, loss_kind, lock_version | BR-08 通過 |
| `item_losses` | (item_id, loss_id) | 全為主屬性 | BR-08 通過 |
| `decision_losses` | (decision_id, loss_id) | assessed_amount | BR-08 通過 |
| `liability_shares` | (decision_id, loss_id, party_id) | share_ratio | BR-08 通過 |
| `risk_objects` | (object_id)、(object_kind, object_ref) | lock_version | BR-09 通過 |
| `insured_subjects` | (subject_id) | subject_type | BR-09 通過 |
| `subject_parties` | (subject_id)、(party_id) | 全為主屬性 | BR-09 通過 |
| `subject_properties` | (subject_id)、(object_id) | 全為主屬性 | BR-09 通過 |
| `subject_liabilities` | (subject_id)、(party_id, scope_ref) | 全為主屬性 | BR-09 通過 |
| `subject_interests` | (subject_id)、(party_id, interest_ref) | 全為主屬性 | BR-09 通過 |
| `subject_groups` | (subject_id)、(rule_ref) | 全為主屬性 | BR-09 通過 |
| `policy_coverages` | (coverage_id)、(policy_version_ref, coverage_ref) | 全為主屬性 | BR-09 通過 |
| `coverage_subjects` | (coverage_id, subject_id) | 全為主屬性 | BR-09 通過 |
| `evidence_sources` | (source_code) | source_name, lock_version | BR-10 通過 |
| `evidence_types` | (type_code) | type_name, lock_version | BR-10 通過 |
| `evidence_records` | (evidence_id)、(source_code, source_ref, version_ref) | type_code, issuer_party_id, received_at | BR-10 通過 |
| `identity_review_evidence` | (identity_entry_id, reviewed_at, evidence_id) | 全為主屬性 | BR-10 通過 |
| `item_evidence` | (item_id, evidence_id) | 全為主屬性 | BR-10 通過 |
| `death_finding_evidence` | (incident_party_id, checked_at, evidence_id) | 全為主屬性 | BR-10 通過 |
| `functional_finding_evidence` | (finding_id, evidence_id) | 全為主屬性 | BR-10 通過 |
| `survival_check_evidence` | (check_id, evidence_id) | 全為主屬性 | BR-10 通過 |
| `diagnosis_evidence` | (incident_party_id, diagnosis_code, confirmed_on, evidence_id) | 全為主屬性 | BR-10 通過 |
| `member_eligibility_evidence` | (subclaim_id, evidence_id) | 全為主屬性 | BR-10 通過 |
| `beneficiary_finding_evidence` | (decision_id, beneficiary_id, evidence_id) | 全為主屬性 | BR-10 通過 |
| `loss_assessment_evidence` | (decision_id, loss_id, evidence_id) | 全為主屬性 | BR-10 通過 |
| `decision_evidence` | (decision_id, evidence_id) | 全為主屬性 | BR-10 通過 |

lock_version 由各自的完整列鍵決定，不是業務候選鍵，也不參與外鍵。憑據鍵與「來源、外部紀錄鍵、版本鍵」各自決定該版本全列。來源名稱只依賴來源碼，類型名稱只依賴類型碼，分別留在目錄。業務引用只存兩端鍵，沒有把來源資料重複寫入認定。

保障鍵決定保單版本與保障項次，版本及項次亦決定保障鍵。保障與標的的配對沒有額外非鍵屬性。子案透過案件和保障各自可取得版本，故不另存版本。兩條路徑須取得同一結果，由觸發器檢查。子型的主鍵與所列 UK 各自決定整列。

住院鍵決定事故當事人鍵，後者決定事故鍵及主體鍵。事故鍵只決定發生日，無法決定唯一主體。住院依這些鍵連回唯一事故與主體。收據的就醫分類由各行彙整，表頭不另保存推算結果。分配鍵與「期次鍵、權利人」可互推，支付明細只引用分配鍵。若承保版本固定決定核賠幣別，須改由承保版本取得幣別並刪除案件幣別欄。

相較 v7.1，本版省略部分來源系統事實，整體轉換不具無損還原性。單表檢查不代表已證實所有外部業務相依。

<a id="checks"></a>

## 5. 完整性與驗收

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
|支付與準備金|每筆分配未付額為本金加有號加減款合計，再減已沖銷額。分別按分配鍵彙總後再連接，避免兩筆扣款與三次支付變成六列。不得超付，代理收款需查授權。同幣別核對支付總額，跨幣依外部換匯憑據核對。準備金依子案與截止日加總異動|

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

### 承保標的的完整性與靜態驗收

|案例|預期結果及執行位置|
|---|---|
|同一車輛列於車體與竊盜保障|一個 PROPERTY 標的，兩列保障對應。相同對應重複寫入由主鍵拒絕|
|用車體保障搭配只有駕駛保障才承保的 B|即使兩者各自存在，子案複合外鍵仍拒絕這個配對|
|案件屬甲版，所選保障屬乙版|子案版本觸發器拒絕。既有案件或保障不可直接改掛版本|
|PARTY 主表沒有子型、填成財物或同時存在兩種子型|延後約束觸發器在交易提交時拒絕。主表與相符子型須同交易新增，不可分開自動提交|
|未具名乘客申請|服務在核定前查核規則版本、成員身分、乘車證明及事件。無資格不得核給，不能另建假承保關係|
|尚未辨識適用保障|保留原申請項目待分案，不建立虛構子案。完全無對應保障的收件退件流程由受理端處理|

寫入端須限制對已承保標的、保障項次及資格規則的原地改寫。標的內容改變時建立新標的及適用版本，避免改變歷史核定。受理端禁止 TRUNCATE 及停用約束。觸發器在一般列寫入時檢查，使用固定且受信任的 schema 搜尋路徑。

### 跨表限制與收據驗收

- 事故當事人容許組織。服務須限制住院、診斷、手術、評估、醫療收據、功能認定及身故僅引用自然人的事故當事人。多人事故中的死亡日若與事故日不同，另建死亡事件並連回原事故。
- 收據行的住院鍵與未配對代碼由 CHECK 保證不可同填。服務在同一交易鎖定、比對收據與住院的 incident_party_id，新增、改掛或變更父列時均須檢查。不同人或不同事故即拒絕。檢視表只回報錯配。核付前逐行檢查已選費用有明確分類，住院費須對應該項指定的住院，未選的其他行不得一起計賠。
- 例示 R1 的第 1、2 行屬住院 A，第 3 行屬住院 B，第 4 行為門診，檢視結果 MIXED、兩次住院、零待查。單獨請領 B 時只引用第 3 行。R2 只有一行待配對住院費，結果 INPATIENT、零次已連住院、一行待查。
- 服務核對損失與申請事故一致、核損項目確屬該子案、責任方參與該事故。每項損失的責任比例合計不可超過一，未查明部分不可自動分攤。財損使用 PROPERTY。定損額與最終給付額各自保存，防止將同一損失跨保障重複給付。
- 本版涵蓋產險共用理賠流程。查勘原件、車籍與建物細節、代位追償、殘值處分及再保攤回未在本庫展開。

### 不依賴醫療表的驗收案例

以下是靜態推演。服務須按給付代碼驗證相應明細，資料庫外鍵僅驗證已填入的關係。

|案例|預期寫入與拒絕條件|
|---|---|
|意外身故，兩名受益人|先傷後亡登錄兩事件，禁止反向成環或連結不同人。同一身故可申請一般、意外兩項，分別核定。核給時查證限 CERTIFIED 或 DECLARED，須與申請同人同事件且未撤銷。若一期核給 100 萬，兩名有權者分 60 萬及 40 萬，失格或放棄者不可分得本金。代領人只記在實際支付|
|失能加重補差額|原判及本次各建一筆認定，本次裁定連 PRIOR、CURRENT，核對同人、時間及適用標準。若依條款本次權利總額 50 萬，已核付 30 萬，本次只核差額 20 萬。不得把舊判與新權利總額直接相加|
|滿期、生存及年金|可由保單版本、案件、子案、到期基準直接起案。應查生存時，證明須指向條款指定者及適用日期，結果為 ALIVE。一次金只建一期。年金逐期核對保證期及生存條件，查核缺漏時阻止該期撥款，先前已付期不受影響|
|純豁免|核准時至少一段免繳，期間起含迄不含。同一裁定同一保費項目不得重疊。不得新增應付期次、分配或撥款。同時申請失能金時另開現金給付子案|
|團體投資型失能給付|用成員期間檢查事發日，核對贖回成交及給付依據。成員退保生效日當天不在保障區間。成交金額與核定金額的差額要能由條款及理算依據解釋|

**v8.3 移轉。** 可修改表首次導入時將既有列的更新鎖初值設為 1，切換前須停止舊版寫入並讓舊畫面重新讀取。契約版次與文件版次不得直接當作更新鎖。 原 evidence_ref 與成員憑證欄 member_ref 須回查來源清單後逐份建檔。先辨識來源、紀錄號、版次及出具者，再按原業務鍵建立引用。原身分申報鍵需另外對照原件項次及新身分記載鍵，保留歷次覆核。無法解析的字串或多值清單留待人工比對，不得以逗號盲拆或假造來源。

**v8.2 移轉。** 原 policy_objects 僅指明版本及財物。先按物件鍵建立 PROPERTY 標的，再依原始保障明細逐筆建立 coverage_subjects，禁止將整張保單的財物配給所有保障。原子案的 coverage_ref 須按案件版本對照實際保障項次，另核實適用標的。多筆候選或缺證時保留原件待覆核，不能由損失物反推。

**較早版本。** v8.1 的單人事件拆成事故及當事人關係。缺少明確證據時不得將不同舊事件自動合併，也不得將舊整張收據的申請關係擴成全行核付。舊版未記載的就醫類別與住院對應先保留未知。 v8.0 的現金核准額可在確認為一次金後移入第一期，應付日須查證。拒賠零額不移作期款，分配改連到期次。舊資料缺少死亡證據、受益資格或承保版次時列為待補，不得用醫療資料推定。以下 DDL 限空白環境，未提供原地移轉腳本。

<a id="ddl"></a>

## 6. 完整 PostgreSQL 16 DDL

供空白 schema 使用，依建表相依順序排列。UUID、外部參照及業務時點由寫入端提供。代碼採穩定字典值，服務端驗證其有效性。建立收據檢視表、4 個觸發器函數與 87 個觸發器，需可用的 PL/pgSQL。未建立角色或資料種子。本文件僅作靜態核對，未執行 SQL 或渲染關係圖。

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
    occurred_on date not null,
    lock_version bigint not null default 1,
    primary key (incident_id),
    check (lock_version >= 1)
);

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

create table incident_roles (
    incident_party_id uuid not null,
    role_code text not null,
    primary key (incident_party_id, role_code),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(role_code) <> '')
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

create table death_findings (
    incident_party_id uuid not null,
    checked_at timestamptz not null,
    finding_code text not null,
    primary key (incident_party_id, checked_at),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(finding_code) <> ''),
    check (finding_code in ('REPORTED','CERTIFIED','DECLARED','REVOKED'))
);

create table incident_links (
    prior_id uuid not null,
    subsequent_id uuid not null,
    primary key (prior_id, subsequent_id),
    foreign key (prior_id) references incidents (incident_id) on delete restrict,
    foreign key (subsequent_id) references incidents (incident_id) on delete restrict,
    check (prior_id <> subsequent_id)
);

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

create table inpatient_stays (
    stay_id uuid not null,
    incident_party_id uuid not null,
    facility_ref text,
    admitted_on date not null,
    discharged_on date,
    lock_version bigint not null default 1,
    primary key (stay_id),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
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
    incident_party_id uuid not null,
    diagnosis_code text not null,
    confirmed_on date not null,
    primary key (incident_party_id, diagnosis_code, confirmed_on),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
    check (btrim(diagnosis_code) <> '')
);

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

create table assessments (
    assessment_id uuid not null,
    incident_party_id uuid not null,
    assessed_on date not null,
    lock_version bigint not null default 1,
    primary key (assessment_id),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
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
    incident_party_id uuid not null,
    currency_code text not null,
    lock_version bigint not null default 1,
    primary key (receipt_ref),
    foreign key (incident_party_id) references incident_parties (incident_party_id) on delete restrict,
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

create table insured_subjects (
    subject_id uuid not null,
    subject_type text not null,
    primary key (subject_id),
    check (btrim(subject_type) <> ''),
    check (subject_type in ('PARTY','PROPERTY','LIABILITY','INTEREST','GROUP'))
);

create table subject_parties (
    subject_id uuid not null,
    party_id uuid not null,
    primary key (subject_id),
    unique (party_id),
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict
);

create table subject_properties (
    subject_id uuid not null,
    object_id uuid not null,
    primary key (subject_id),
    unique (object_id),
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
    foreign key (object_id) references risk_objects (object_id) on delete restrict
);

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

create table subject_groups (
    subject_id uuid not null,
    rule_ref text not null,
    primary key (subject_id),
    unique (rule_ref),
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict,
    check (btrim(rule_ref) <> '')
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
    subject_id uuid not null,
    primary key (coverage_id, subject_id),
    foreign key (coverage_id) references policy_coverages (coverage_id) on delete restrict,
    foreign key (subject_id) references insured_subjects (subject_id) on delete restrict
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
    subject_id uuid not null,
    benefit_code text not null,
    lock_version bigint not null default 1,
    primary key (subclaim_id),
    foreign key (claim_id) references policy_claims (claim_id) on delete restrict,
    foreign key (coverage_id, subject_id) references coverage_subjects (coverage_id, subject_id) on delete restrict,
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
    party_id uuid not null,
    lock_version bigint not null default 1,
    primary key (subclaim_id),
    foreign key (subclaim_id) references subclaims (subclaim_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (lock_version >= 1)
);

create table member_eligibility (
    subclaim_id uuid not null,
    party_id uuid not null,
    covered_from date,
    covered_until date,
    lock_version bigint not null default 1,
    primary key (subclaim_id),
    foreign key (subclaim_id) references subclaims (subclaim_id) on delete restrict,
    foreign key (party_id) references parties (party_id) on delete restrict,
    check (covered_until is null or (covered_from is not null and covered_until > covered_from)),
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

create table decision_deaths (
    decision_id uuid not null,
    incident_party_id uuid not null,
    checked_at timestamptz not null,
    primary key (decision_id),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    foreign key (incident_party_id, checked_at) references death_findings (incident_party_id, checked_at) on delete restrict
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

create table decision_findings (
    decision_id uuid not null,
    finding_id uuid not null,
    basis_role text not null,
    primary key (decision_id, finding_id),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    foreign key (finding_id) references functional_findings (finding_id) on delete restrict,
    check (btrim(basis_role) <> ''),
    check (basis_role in ('CURRENT','PRIOR'))
);

create table decision_survival (
    decision_id uuid not null,
    check_id uuid not null,
    primary key (decision_id),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    foreign key (check_id) references survival_checks (check_id) on delete restrict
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

create table installment_survival (
    installment_id uuid not null,
    check_id uuid not null,
    primary key (installment_id, check_id),
    foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
    foreign key (check_id) references survival_checks (check_id) on delete restrict
);

create table installment_findings (
    installment_id uuid not null,
    finding_id uuid not null,
    primary key (installment_id, finding_id),
    foreign key (installment_id) references benefit_installments (installment_id) on delete restrict,
    foreign key (finding_id) references functional_findings (finding_id) on delete restrict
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

create table item_losses (
    item_id uuid not null,
    loss_id uuid not null,
    primary key (item_id, loss_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (loss_id) references losses (loss_id) on delete restrict
);

create table decision_losses (
    decision_id uuid not null,
    loss_id uuid not null,
    assessed_amount numeric(22,4) not null,
    primary key (decision_id, loss_id),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    foreign key (loss_id) references losses (loss_id) on delete restrict,
    check (assessed_amount <> 'NaN'::numeric),
    check (assessed_amount >= 0)
);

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

create table identity_review_evidence (
    identity_entry_id uuid not null,
    reviewed_at timestamptz not null,
    evidence_id uuid not null,
    primary key (identity_entry_id, reviewed_at, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (identity_entry_id, reviewed_at) references identity_reviews (identity_entry_id, reviewed_at) on delete restrict
);

create table item_evidence (
    item_id uuid not null,
    evidence_id uuid not null,
    primary key (item_id, evidence_id),
    foreign key (item_id) references submission_items (item_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table death_finding_evidence (
    incident_party_id uuid not null,
    checked_at timestamptz not null,
    evidence_id uuid not null,
    primary key (incident_party_id, checked_at, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (incident_party_id, checked_at) references death_findings (incident_party_id, checked_at) on delete restrict
);

create table functional_finding_evidence (
    finding_id uuid not null,
    evidence_id uuid not null,
    primary key (finding_id, evidence_id),
    foreign key (finding_id) references functional_findings (finding_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table survival_check_evidence (
    check_id uuid not null,
    evidence_id uuid not null,
    primary key (check_id, evidence_id),
    foreign key (check_id) references survival_checks (check_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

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

create table member_eligibility_evidence (
    subclaim_id uuid not null,
    evidence_id uuid not null,
    primary key (subclaim_id, evidence_id),
    foreign key (subclaim_id) references member_eligibility (subclaim_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create table beneficiary_finding_evidence (
    decision_id uuid not null,
    beneficiary_id uuid not null,
    evidence_id uuid not null,
    primary key (decision_id, beneficiary_id, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (decision_id, beneficiary_id) references beneficiary_findings (decision_id, beneficiary_id) on delete restrict
);

create table loss_assessment_evidence (
    decision_id uuid not null,
    loss_id uuid not null,
    evidence_id uuid not null,
    primary key (decision_id, loss_id, evidence_id),
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict,
    foreign key (decision_id, loss_id) references decision_losses (decision_id, loss_id) on delete restrict
);

create table decision_evidence (
    decision_id uuid not null,
    evidence_id uuid not null,
    primary key (decision_id, evidence_id),
    foreign key (decision_id) references decisions (decision_id) on delete restrict,
    foreign key (evidence_id) references evidence_records (evidence_id) on delete restrict
);

create index ix_identity_reviews_party_id on identity_reviews (party_id);
create index ix_submission_items_submission_id on submission_items (submission_id);
create index ix_item_parties_party_id on item_parties (party_id);
create index ix_incident_parties_party_id on incident_parties (party_id);
create index ix_item_incidents_incident_id on item_incidents (incident_id);
create index ix_incident_links_subsequent_id on incident_links (subsequent_id);
create index ix_functional_findings_incident_party_id on functional_findings (incident_party_id);
create index ix_survival_checks_party_id on survival_checks (party_id);
create index ix_inpatient_stays_incident_party_id on inpatient_stays (incident_party_id);
create index ix_item_stays_stay_id on item_stays (stay_id);
create index ix_procedures_incident_party_id on procedures (incident_party_id);
create index ix_assessments_incident_party_id on assessments (incident_party_id);
create index ix_assessment_results_instrument_code on assessment_results (instrument_code, version_code, metric_code);
create index ix_medical_receipts_incident_party_id on medical_receipts (incident_party_id);
create index ix_receipt_lines_stay_id on receipt_lines (stay_id);
create index ix_item_receipt_lines_receipt_ref on item_receipt_lines (receipt_ref, line_no);
create index ix_policy_roles_party_id on policy_roles (party_id);
create index ix_policy_claims_policy_version_ref on policy_claims (policy_version_ref);
create index ix_subclaims_claim_id on subclaims (claim_id);
create index ix_subclaims_coverage_id on subclaims (coverage_id, subject_id);
create index ix_item_subclaims_subclaim_id on item_subclaims (subclaim_id);
create index ix_benefit_due_events_party_id on benefit_due_events (party_id);
create index ix_member_eligibility_party_id on member_eligibility (party_id);
create index ix_reserve_movements_subclaim_id on reserve_movements (subclaim_id);
create index ix_decision_deaths_incident_party_id on decision_deaths (incident_party_id, checked_at);
create index ix_decision_causes_incident_id on decision_causes (incident_id, cause_code);
create index ix_decision_findings_finding_id on decision_findings (finding_id);
create index ix_decision_survival_check_id on decision_survival (check_id);
create index ix_fund_redemptions_decision_id on fund_redemptions (decision_id);
create index ix_beneficiary_findings_beneficiary_id on beneficiary_findings (beneficiary_id);
create index ix_installment_survival_check_id on installment_survival (check_id);
create index ix_installment_findings_finding_id on installment_findings (finding_id);
create index ix_allocations_beneficiary_id on allocations (beneficiary_id);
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
    if new.policy_version_ref is distinct from old.policy_version_ref then
        raise exception 'Policy version cannot be reassigned';
    end if;
    return new;
end;
$$;

create trigger fix_claim_version before update on policy_claims
for each row execute function prevent_version_move();

create trigger fix_coverage_version before update on policy_coverages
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

create trigger write_incident_parties before insert or update or delete on incident_parties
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

create trigger write_risk_objects before insert or update or delete on risk_objects
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_policy_claims before insert or update or delete on policy_claims
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_subclaims before insert or update or delete on subclaims
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_benefit_due_events before insert or update or delete on benefit_due_events
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_member_eligibility before insert or update or delete on member_eligibility
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_losses before insert or update or delete on losses
for each row execute function enforce_row_write_mode('VERSIONED');

create trigger write_party_identifiers before update on party_identifiers
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_parties before update on item_parties
for each row execute function enforce_row_write_mode('LINK');

create trigger write_incident_roles before update on incident_roles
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

create trigger write_item_losses before update on item_losses
for each row execute function enforce_row_write_mode('LINK');

create trigger write_item_evidence before update on item_evidence
for each row execute function enforce_row_write_mode('LINK');

create trigger write_evidence_records before update or delete on evidence_records
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_identity_evidence before update or delete on identity_evidence
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_identity_reviews before update or delete on identity_reviews
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_death_findings before update or delete on death_findings
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_functional_findings before update or delete on functional_findings
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_survival_checks before update or delete on survival_checks
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_diagnoses before update or delete on diagnoses
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_assessment_metrics before update or delete on assessment_metrics
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_policy_versions before update or delete on policy_versions
for each row execute function enforce_row_write_mode('APPEND');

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

create trigger write_policy_roles before update or delete on policy_roles
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decisions before update or delete on decisions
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

create trigger write_allocations before update or delete on allocations
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_adjustments before update or delete on adjustments
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_payouts before update or delete on payouts
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_payout_lines before update or delete on payout_lines
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_decision_losses before update or delete on decision_losses
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_liability_shares before update or delete on liability_shares
for each row execute function enforce_row_write_mode('APPEND');

create trigger write_identity_review_evidence before update or delete on identity_review_evidence
for each row execute function enforce_row_write_mode('APPEND');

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
       count(*) filter (where s.incident_party_id <> r.incident_party_id) as mismatched_lines
from medical_receipts r
left join receipt_lines l on l.receipt_ref = r.receipt_ref
left join inpatient_stays s on s.stay_id = l.stay_id
group by r.receipt_ref;
```
