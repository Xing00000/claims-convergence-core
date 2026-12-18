# 理賠規則定義 ERD｜v0.1.9

本版擴充集合運算、共用子規則及批註覆寫。相容於 v0.1.9 [通用核心](./insurance_claims_v0_1_9.md)及[給付查核能力](./domains/benefit_checks.sql)。範例模型的內容版次獨立管理。執行紀錄另見[執行來源及重播](./claims_rule_engine_review.md)。

**識別鍵**　`model_id` 由 PostgreSQL 18 預設 `uuidv7()`。服務預配或匯入時傳原值，版本依業務欄位判斷。

**BR-84 計算責任**　規則引擎輸出金額、上限與採用版本。分配、準備金、請款各由權責服務計算並獨立保存原始輸入、結果和演算法版本。資料庫核對關聯、版本、金額守恆與授權。詳見[服務計算契約](./claims_rule_definitions.md#service84)。

**BR-83 核對**　實支按申請項目及分攤鍵採用，原幣控額後逐行轉案件幣。受領停領不改變給付權利。給付查核模組須按判準指定查驗時點。詳見[逐案靜態反證](acceptance/claims.feature)。

**通用費用（BR-82）**　[統一核心](./insurance_claims_v0_1_9.md#expense82)與[給付查核能力](./domains/benefit_checks.sql)共用憑證、費用行及分攤序號。規則輸入 `self_paid` 表示依證據核實的自付額，不可直接代入原列金額 `line_amount`。需要逐筆就醫的規則在核心 `rule_fact_inputs` 指定 `expense_encounters` 且 `allow_absence=false`。重播使用封存的版本與分攤鍵。

**受領指定（BR-81）**　規則引擎保留給付認定及理算依據。分配封存後，由理賠端另行核定實際收款人。代領人更換沿用原核賠與分配，依受領明細鍵追查原付款。詳見[統一核心](./insurance_claims_v0_1_9.md#recipients)及[給付查核能力](./domains/benefit_checks.sql)。

本版採 CORE-2 規則語言。15 張規則定義表加上 2 張發布紀錄表。

**這份設計讓規則作者直接在資料表定義可執行的決策。** 一筆規則列指定條件與結果。條件、公式和子決策都能重複引用。修改金額只換參數資料，改優先順序只換規則列，新增既有運算子可組成的公式只增節點與引數。正式修改建立新模型版本。

[看規則怎麼存](#example) · [ERD](#erd) · [資料字典](#dict) · [建表及規則範例](#sql) · [靜態試算](#test)

<a id="example"></a>
## 1　先看一條真正存得下來的規則

依富邦人壽全鑫一年期住院醫療健康保險附約的 [住院給付涵蓋範圍](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L137-L147)、[門診手術算法](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L156)、[重複給付與次數](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L171-L183)及[計劃別附表](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L389-L399)，取健保身分門診手術片段。假定已符合手術資格、費用分類及其他前置條件，另由後續決策處理同場同部位互斥及年度總額。這不是整張保單的自動核賠結論。

|決策表|命中策略|順序|條件節點|結果節點|保險意義|
|---|---|---:|---|---|---|
|deductible|UNIQUE|10|p1|d1|計劃 1 自負額 15,000|
|deductible|UNIQUE|20|p2|d2|計劃 2 自負額 20,000|
|screen|FIRST|10|already|duplicate|同日門診手術已依第 8 條第 3 項第 8 或 9 款給付|
|screen|FIRST|20|full|exhausted|該保單年度已給付六次|
|screen|FIRST|30|always|ok|進入金額試算|
|reason|UNIQUE|10|known_plan|screen|計劃必須先命中有效自負額|
|amount|FIRST|10|allowed|positive|取經扣抵且受限額限制的金額|
|amount|FIRST|20|always|zero|前置限制命中，這個片段給付零元|

兩項限制同時成立時先列重複給付理由，為範例的顯示順序假設。兩項皆使金額為零。PROCEED 僅表示可進入金額公式，費用未超過自負額時仍會得到零。

**公式由資料列組成。** 下表的第 1、2 引數實際各存一行，位置決定扣減方向。

|節點|基本運算|第 1 引數|第 2 引數|
|---|---|---|---|
|already|EXISTS|days|same_day|
|full|GE|prior|max_count|
|offset|MAX|deductible|other|
|net|SUB|cost|offset|
|limit|SUB|cap|deductible|
|bounded|MIN|net|limit|
|positive|MAX|zero|bounded|

以計劃 1、費用 20,000、無其他正本實支、年度已給付五次為例，淨費用 5,000，扣自負額後的限額 10,000，應計 5,000。若同日手術已由指定款次給付，命中第一列，金額為 0。上一筆住院決定的總額不參與比較。

## 2　設計邊界

- **BR-01　版本。** 模型可供多個商品重用。模型版以 UUID 識別，模型代碼與內容版次另設唯一鍵。商品效期、條款版、給付類別沿用核心 product.benefit_rules 及 product.calculation_rule_versions。保單不增加版本。
- **BR-02　運算。** 一個模型內每個節點代碼唯一。節點恰為輸入、常數、運算、決策表、欄位引用或子規則呼叫其中一種。所有內部邊以模型版加節點代碼參照，禁止跨版混用。引數和規則列分別表達有序運算及業務決策。
- **BR-03　資料。** 輸入只定義取值介面。跨給付輸入從允許的來源給付及款次取聯集。每個來源款次相對於該次綁定所解析的來源條款版，無法唯一解析就停止發布。商品的來源給付代碼須能映射至契約項次，避免誤用不同附約。常數每列一個有型別值，多計劃與級距由決策表選出。
- **BR-04　輸出。** 每份模型可公開多個入口，同一核心給付規則版本綁定一份完整模型。共享子公式以同版節點引用。獨立發布的其他給付經輸入介面取值，禁止暗中讀取另一份模型的最新版本。
- **BR-05　發布。** 採整份模型快照。先編輯定義、驗證與編譯，再登錄核心規則版本及綁定。artifact_ref 存編譯成品摘要，關聯資料是規則原始定義。封存後複製成新版修改。先安裝重播擴充，詳見 [BR-85 建置與驗收](README.md)。

- **BR-06　集合。** 每筆輸入在本次集合內有唯一 id。同日不同筆保留兩列。欄位名稱只在所屬集合內唯一，查詢與分組均以節點及引數表達。
- **BR-07　共用。** 呼叫節點固定一個被呼叫版本及一個輸出，參數以子模型輸入名逐一對應。禁止遞迴。被呼叫者僅接收明示參數。
- **BR-08　批註。** 每個輸出對同批註最多一個替代入口，順位在該輸出內唯一。批註適用性及數字順位均由簽核規則決定。順位最小者優先，原輸出保留。

<a id="erd"></a>
## 3　規則定義關聯圖

實線表示父鍵參與子表主鍵，虛線為其他參照。節點的六種子型須互斥且完備。圖上零或一表示各單獨子型的基數。UK1 表示整組欄位合計唯一。

### 圖 1　先從商品找到模型，再由具名輸出找到決策入口。

```mermaid
erDiagram
  direction TB
  model_versions["model_versions　規則模型版本"] {
    uuid model_id PK
    text model_code  "UK1"
    text version_code  "UK1"
    text language_version
  }
  bindings["bindings　商品給付規則綁定"] {
    uuid model_id FK
    uuid rule_version_id PK,FK
  }
  nodes["nodes　規則節點"] {
    uuid model_id PK,FK
    text node_code PK
  }
  outputs["outputs　模型輸出"] {
    uuid model_id PK,FK
    text output_code PK
    text node_code FK
  }
  benefit_rules["product.benefit_rules　核心商品給付規則"]
  model_versions ||..o{ bindings : "所屬版本"
  benefit_rules ||--o| bindings : "商品規則"
  model_versions ||--o{ nodes : "所屬版本"
  nodes ||..o{ outputs : "讀取結果"
```

### 圖 2　取值定義與常數分存。跨給付款次可有多筆。

```mermaid
erDiagram
  direction TB
  input_nodes["input_nodes　輸入定義"] {
    uuid model_id PK,FK
    text node_code PK,FK
    text source_code
    text value_type
  }
  benefit_inputs["benefit_inputs　跨給付來源條件"] {
    uuid model_id PK,FK
    text node_code PK,FK
    text benefit_code PK,FK
    text provision_ref PK
  }
  constants["constants　規則常數與參數"] {
    uuid model_id PK,FK
    text node_code PK,FK
    text value_type
    text literal_value
  }
  nodes["nodes　規則節點"]
  benefit_types["product.benefit_types　給付類別"]
  nodes ||--o| input_nodes : "定義節點"
  input_nodes ||--o{ benefit_inputs : "限制輸入"
  benefit_types ||--o{ benefit_inputs : "來源給付"
  nodes ||--o| constants : "定義節點"
```

### 圖 3　一個公式可引用另一公式。相同節點可出現在多個引數位置。

```mermaid
erDiagram
  direction TB
  operations["operations　公式與條件運算"] {
    uuid model_id PK,FK
    text node_code PK,FK
    text operator_code
  }
  arguments["arguments　運算引數"] {
    uuid model_id PK,FK
    text node_code PK,FK
    integer position_no PK
    text operand_code FK
  }
  nodes["nodes　規則節點"]
  nodes ||--o| operations : "定義節點"
  operations ||--o{ arguments : "運算擁有者"
  nodes ||..o{ arguments : "引用值"
```

### 圖 4　每列分別引用條件與結果，結果也可以是一張子決策表。

```mermaid
erDiagram
  direction TB
  decision_tables["decision_tables　決策表"] {
    uuid model_id PK,FK
    text node_code PK,FK
    text hit_policy
  }
  decision_rows["decision_rows　決策規則列"] {
    uuid model_id PK,FK
    text node_code PK,FK
    integer row_no PK
    text condition_code FK
    text result_code FK
  }
  nodes["nodes　規則節點"]
  nodes ||--o| decision_tables : "定義節點"
  decision_tables ||--o{ decision_rows : "所屬決策表"
  nodes ||..o{ decision_rows : "布林判斷"
  nodes ||..o{ decision_rows : "命中結果"
```

### 圖 5　欄位限定在指定集合的單一成員上求值。

```mermaid
erDiagram
  direction TB
  row_fields["row_fields　集合欄位引用"] {
    uuid model_id PK,FK "UK1"
    text node_code PK,FK
    text input_code FK "UK1"
    text field_code  "UK1"
    text value_type
  }
  nodes["nodes　規則節點"]
  input_nodes["input_nodes　輸入定義"]
  nodes ||--o| row_fields : "定義節點"
  input_nodes ||..o{ row_fields : "集合來源"
```

### 圖 6　子規則固定版本和輸出，每個參數分別連到本地節點。

```mermaid
erDiagram
  direction TB
  model_calls["model_calls　共用子規則呼叫"] {
    uuid model_id PK,FK
    text node_code PK,FK
    uuid callee_id FK
    text output_code FK
  }
  call_arguments["call_arguments　子規則參數對應"] {
    uuid model_id PK,FK
    text node_code PK,FK
    text parameter_code PK
    text argument_code FK
  }
  nodes["nodes　規則節點"]
  outputs["outputs　模型輸出"]
  nodes ||--o| model_calls : "定義節點"
  outputs ||..o{ model_calls : "被呼叫的輸出"
  model_calls ||--o{ call_arguments : "呼叫位置"
  nodes ||..o{ call_arguments : "本地運算值"
```

### 圖 7　有效批註按順位改用同型別的替代節點。

```mermaid
erDiagram
  direction TB
  output_overrides["output_overrides　批註輸出覆寫"] {
    uuid model_id PK,FK "UK1"
    text output_code PK,FK "UK1"
    uuid modifier_id PK,FK
    integer priority_no  "UK1"
    text replacement_code FK
  }
  outputs["outputs　模型輸出"]
  clause_versions["product.clause_versions　批註條款版本"]
  nodes["nodes　規則節點"]
  outputs ||--o{ output_overrides : "原輸出"
  clause_versions ||--o{ output_overrides : "批註版本"
  nodes ||..o{ output_overrides : "替代入口"
```

<a id="dict"></a>
## 4　逐欄資料字典與正規化

全部欄位必填。FK 群組按列出的順序整組參照，刪除限制為 RESTRICT。模型版選 UUID 為主鍵，另保留代碼與版次的業務唯一性。局部節點、位置、順序以模型內自然鍵定位，不額外增加流水號。

### 4.1　`rules.model_versions`　規則模型版本

每列代表可單獨編譯的一份完整規則內容。

主鍵 `(model_id)`，其他候選鍵 `(model_code, version_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK|模型版本主鍵，避免複製整組版本代碼到每個子表|
|model_code|text|UK1|跨版本不變的模型名稱|
|version_code|text|UK1|同一模型內唯一的內容版次|
|language_version|text|—|固定運算子、型別與缺值語意的版本|

### 4.2　`rules.nodes`　規則節點

每列代表一個可被條件、公式或輸出引用的具名值。

主鍵 `(model_id, node_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK|模型內的具名運算節點，供其他規則重複引用|

- FK1 (model_id) → rules.model_versions (model_id)

### 4.3　`rules.input_nodes`　輸入定義

每列代表一個外部資料需求，只定義如何取得值。

主鍵 `(model_id, node_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|模型內的具名運算節點，供其他規則重複引用|
|source_code|text|—|資料提供者的欄位或集合代碼，連到已核准的輸入介面|
|value_type|text|—|要求提供的型別，區分金額、次數、日期與集合|

- FK1 (model_id, node_code) → rules.nodes (model_id, node_code)

### 4.4　`rules.benefit_inputs`　跨給付來源條件

每列代表跨給付輸入所查的一個來源給付及款次。

主鍵 `(model_id, node_code, benefit_code, provision_ref)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|模型內的具名運算節點，供其他規則重複引用|
|benefit_code|text|PK、FK2|來源給付類別，實際承保項次由契約對應決定|
|provision_ref|text|PK|適用來源條款內的款次定位，例如 8.3.9|

- FK1 (model_id, node_code) → rules.input_nodes (model_id, node_code)
- FK2 (benefit_code) → product.benefit_types (benefit_code)

### 4.5　`rules.constants`　規則常數與參數

每列代表一個有名稱及型別的常數，例如某計劃自負額。

主鍵 `(model_id, node_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|模型內的具名運算節點，供其他規則重複引用|
|value_type|text|—|決定如何解讀值與檢查單位|
|literal_value|text|—|單一常數的標準字面值，禁止公式與清單|

- FK1 (model_id, node_code) → rules.nodes (model_id, node_code)

### 4.6　`rules.operations`　公式與條件運算

每列代表一次函數呼叫，結果型別由運算子及引數推導。

主鍵 `(model_id, node_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|模型內的具名運算節點，供其他規則重複引用|
|operator_code|text|—|指定語言版本內的基本函數，例如 SUB 或 AND|

- FK1 (model_id, node_code) → rules.nodes (model_id, node_code)

### 4.7　`rules.arguments`　運算引數

每列代表一個運算在指定順序引用的另一個節點。

主鍵 `(model_id, node_code, position_no)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1、FK2|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|被定義的運算|
|position_no|integer|PK|引數次序，確保減法及除法方向正確|
|operand_code|text|FK2|作為引數的節點，可再次引用同一節點|

- FK1 (model_id, node_code) → rules.operations (model_id, node_code)
- FK2 (model_id, operand_code) → rules.nodes (model_id, node_code)

### 4.8　`rules.decision_tables`　決策表

每列代表一張傳回單一值的決策表，可被其他決策引用。

主鍵 `(model_id, node_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|模型內的具名運算節點，供其他規則重複引用|
|hit_policy|text|—|FIRST 按順序取第一筆，UNIQUE 要求恰一筆命中|

- FK1 (model_id, node_code) → rules.nodes (model_id, node_code)

### 4.9　`rules.decision_rows`　決策規則列

每列代表一個有順序的條件與結果配對。

主鍵 `(model_id, node_code, row_no)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1、FK2、FK3|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|所屬決策表|
|row_no|integer|PK|同表內的判斷順序，允許不連號|
|condition_code|text|FK2|指向布林條件，預設列可引用布林真|
|result_code|text|FK3|指向條件成立時取用的結果或公式|

- FK1 (model_id, node_code) → rules.decision_tables (model_id, node_code)
- FK2 (model_id, condition_code) → rules.nodes (model_id, node_code)
- FK3 (model_id, result_code) → rules.nodes (model_id, node_code)

### 4.10　`rules.outputs`　模型輸出

每列代表一個提供給呼叫者的具名結果。

主鍵 `(model_id, output_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1|固定規則模型版本，禁止跨版拼接|
|output_code|text|PK|穩定輸出名稱，與內部節點名稱解耦|
|node_code|text|FK1|對外輸出的運算或決策入口|

- FK1 (model_id, node_code) → rules.nodes (model_id, node_code)

### 4.11　`rules.bindings`　商品給付規則綁定

每列代表核心的一個給付規則版本指定一份完整模型。

主鍵 `(rule_version_id)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|FK1|指定要載入的完整模型版本|
|rule_version_id|uuid|PK、FK2|沿用核心的商品、條款版、給付及規則效期|

- FK1 (model_id) → rules.model_versions (model_id)
- FK2 (rule_version_id) → product.benefit_rules (rule_version_id)

### 4.12　`rules.row_fields`　集合欄位引用

每列代表一個能在集合列內求值的欄位節點。

主鍵 `(model_id, node_code)`，其他候選鍵 `(model_id, input_code, field_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、UK1、FK1、FK2|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|模型內的具名運算節點，供其他規則重複引用|
|input_code|text|UK1、FK2|限定所屬的集合輸入節點|
|field_code|text|UK1|來源列內的欄位識別|
|value_type|text|—|逐列驗證的純量型別|

- FK1 (model_id, node_code) → rules.nodes (model_id, node_code)
- FK2 (model_id, input_code) → rules.input_nodes (model_id, node_code)

### 4.13　`rules.model_calls`　共用子規則呼叫

每列代表一個指向固定模型版本及公開輸出的呼叫節點。

主鍵 `(model_id, node_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|模型內的具名運算節點，供其他規則重複引用|
|callee_id|uuid|FK2|固定被呼叫版本，不隨最新版本漂移|
|output_code|text|FK2|指定該版的公開輸出|

- FK1 (model_id, node_code) → rules.nodes (model_id, node_code)
- FK2 (callee_id, output_code) → rules.outputs (model_id, output_code)

### 4.14　`rules.call_arguments`　子規則參數對應

每列代表一個呼叫的其中一個具名輸入映射。

主鍵 `(model_id, node_code, parameter_code)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、FK1、FK2|固定規則模型版本，禁止跨版拼接|
|node_code|text|PK、FK1|模型內的具名運算節點，供其他規則重複引用|
|parameter_code|text|PK|子模型輸入節點名稱，由編譯器依被呼叫版本驗證|
|argument_code|text|FK2|提供參數值的本地節點|

- FK1 (model_id, node_code) → rules.model_calls (model_id, node_code)
- FK2 (model_id, argument_code) → rules.nodes (model_id, node_code)

### 4.15　`rules.output_overrides`　批註輸出覆寫

每列代表某輸出適用一版批註時的替代規則。

主鍵 `(model_id, output_code, modifier_id)`，其他候選鍵 `(model_id, output_code, priority_no)`。

|欄位|型別|鍵組|必要性|
|---|---|---|---|
|model_id|uuid|PK、UK1、FK1、FK3|固定規則模型版本，禁止跨版拼接|
|output_code|text|PK、UK1、FK1|被覆寫的公開結果|
|modifier_id|uuid|PK、FK2|已核准的批註條款版本|
|priority_no|integer|UK1|數字小者優先，同輸出不得並列|
|replacement_code|text|FK3|同模型內替代原入口的節點|

- FK1 (model_id, output_code) → rules.outputs (model_id, output_code)
- FK2 (modifier_id) → product.clause_versions (clause_version_id)
- FK3 (model_id, replacement_code) → rules.nodes (model_id, node_code)

### 相依檢查

兩份核心各核對 24 組外鍵。範例 415 列的候選鍵及模型內部參照已逐筆靜態核對，外部商品及批註資料須由實際目錄供應。

依 BR-01 至 BR-08，假設同一資料來源代碼的型別由該版介面宣告，允許不同節點採用不同投影。以下每個候選鍵決定全列，主屬性為所有候選鍵的聯集。各值為單一原子，無多值欄。以完整鍵決定其餘欄位的相依集合檢查，沒有部分相依或非鍵傳遞相依。

|表|決定項|非主屬性|3NF|
|---|---|---|---|
|model_versions|PK、UK1|language_version|在所列假設下通過|
|nodes|PK|無|在所列假設下通過|
|input_nodes|PK|source_code, value_type|在所列假設下通過|
|benefit_inputs|PK|無|在所列假設下通過|
|constants|PK|value_type, literal_value|在所列假設下通過|
|operations|PK|operator_code|在所列假設下通過|
|arguments|PK|operand_code|在所列假設下通過|
|decision_tables|PK|hit_policy|在所列假設下通過|
|decision_rows|PK|condition_code, result_code|在所列假設下通過|
|outputs|PK|node_code|在所列假設下通過|
|bindings|PK|model_id|在所列假設下通過|
|row_fields|PK、UK1|value_type|在所列假設下通過|
|model_calls|PK|callee_id, output_code|在所列假設下通過|
|call_arguments|PK|argument_code|在所列假設下通過|
|output_overrides|PK、UK1|replacement_code|在所列假設下通過|

若把 hit_policy 複製到每一條決策列，會只依賴模型與表名，形成部分相依。因此由決策表保存，兩者交集是決策表完整鍵，能無損接回有規則列的資料。若企業資料目錄已強制每個 source_code 全域只有一種型別，應移除 input_nodes.value_type 並改從目錄取得。call_arguments 不重存 callee_id，避免呼叫節點決定被呼叫版本而造成部分相依。

<a id="sql"></a>
## 5　PostgreSQL 18 完整定義及範例資料

搭配 v0.1.9 通用或壽險精簡版任一核心及重播擴充。寫入模型與發布事件須使用 SERIALIZABLE。依賴既有 product.benefit_types、product.benefit_rules 和 product.clause_versions。下列第一段建立定義表。第二段是可讀回的完整範例模型，假設已存在 INPATIENT 給付類別，批註範例的 modifier_id 亦須先對應實際批註版本。外部鍵不存在時請將展示鍵改為測試目錄中的對應鍵。第三段示範綁定，目標核心規則版本須已建妥。

```sql
create schema rules;

create table rules.model_versions (
  model_id uuid not null default uuidv7(),
  model_code text not null check (btrim(model_code) <> ''),
  version_code text not null check (btrim(version_code) <> ''),
  language_version text not null check (btrim(language_version) <> ''),
  primary key (model_id),
  unique (model_code, version_code)
);

create table rules.nodes (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id) references rules.model_versions (model_id) on delete restrict
);

create table rules.input_nodes (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  source_code text not null check (btrim(source_code) <> ''),
  value_type text not null check (btrim(value_type) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (value_type in ('NUMBER','MONEY','DATE','BOOLEAN','CODE','DATE_SET','INSTANT','ROWS','BENEFIT_ROWS'))
);

create table rules.benefit_inputs (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  benefit_code text not null check (btrim(benefit_code) <> ''),
  provision_ref text not null check (btrim(provision_ref) <> ''),
  primary key (model_id, node_code, benefit_code, provision_ref),
  foreign key (model_id, node_code) references rules.input_nodes (model_id, node_code) on delete restrict,
  foreign key (benefit_code) references product.benefit_types (benefit_code) on delete restrict
);

create table rules.constants (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  value_type text not null check (btrim(value_type) <> ''),
  literal_value text not null check (btrim(literal_value) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (value_type in ('NUMBER','MONEY','DATE','BOOLEAN','CODE'))
);

create table rules.operations (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  operator_code text not null check (btrim(operator_code) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict
);

create table rules.arguments (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  position_no integer not null check (position_no>0),
  operand_code text not null check (btrim(operand_code) <> ''),
  primary key (model_id, node_code, position_no),
  foreign key (model_id, node_code) references rules.operations (model_id, node_code) on delete restrict,
  foreign key (model_id, operand_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (node_code<>operand_code)
);

create table rules.decision_tables (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  hit_policy text not null check (btrim(hit_policy) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (hit_policy in ('FIRST','UNIQUE'))
);

create table rules.decision_rows (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  row_no integer not null check (row_no>0),
  condition_code text not null check (btrim(condition_code) <> ''),
  result_code text not null check (btrim(result_code) <> ''),
  primary key (model_id, node_code, row_no),
  foreign key (model_id, node_code) references rules.decision_tables (model_id, node_code) on delete restrict,
  foreign key (model_id, condition_code) references rules.nodes (model_id, node_code) on delete restrict,
  foreign key (model_id, result_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (node_code<>condition_code and node_code<>result_code)
);

create table rules.outputs (
  model_id uuid not null,
  output_code text not null check (btrim(output_code) <> ''),
  node_code text not null check (btrim(node_code) <> ''),
  primary key (model_id, output_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict
);

create table rules.bindings (
  model_id uuid not null,
  rule_version_id uuid not null,
  primary key (rule_version_id),
  foreign key (model_id) references rules.model_versions (model_id) on delete restrict,
  foreign key (rule_version_id) references product.benefit_rules (rule_version_id) on delete restrict
);

create table rules.row_fields (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  input_code text not null check (btrim(input_code) <> ''),
  field_code text not null check (btrim(field_code) <> ''),
  value_type text not null check (btrim(value_type) <> ''),
  primary key (model_id, node_code),
  unique (model_id, input_code, field_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  foreign key (model_id, input_code) references rules.input_nodes (model_id, node_code) on delete restrict,
  check (value_type in ('MONEY','NUMBER','CODE','DATE','INSTANT','BOOLEAN'))
);

create table rules.model_calls (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  callee_id uuid not null,
  output_code text not null check (btrim(output_code) <> ''),
  primary key (model_id, node_code),
  foreign key (model_id, node_code) references rules.nodes (model_id, node_code) on delete restrict,
  foreign key (callee_id, output_code) references rules.outputs (model_id, output_code) on delete restrict,
  check (model_id<>callee_id)
);

create table rules.call_arguments (
  model_id uuid not null,
  node_code text not null check (btrim(node_code) <> ''),
  parameter_code text not null check (btrim(parameter_code) <> ''),
  argument_code text not null check (btrim(argument_code) <> ''),
  primary key (model_id, node_code, parameter_code),
  foreign key (model_id, node_code) references rules.model_calls (model_id, node_code) on delete restrict,
  foreign key (model_id, argument_code) references rules.nodes (model_id, node_code) on delete restrict,
  check (node_code<>argument_code)
);

create table rules.output_overrides (
  model_id uuid not null,
  output_code text not null check (btrim(output_code) <> ''),
  modifier_id uuid not null,
  priority_no integer not null check (priority_no>0),
  replacement_code text not null check (btrim(replacement_code) <> ''),
  primary key (model_id, output_code, modifier_id),
  unique (model_id, output_code, priority_no),
  foreign key (model_id, output_code) references rules.outputs (model_id, output_code) on delete restrict,
  foreign key (modifier_id) references product.clause_versions (clause_version_id) on delete restrict,
  foreign key (model_id, replacement_code) references rules.nodes (model_id, node_code) on delete restrict
);
-- BR-85. One local snapshot per released benefit, including shared callees.
create table rules.release_manifests (
 rule_version_id uuid not null references rules.bindings(rule_version_id),
 source_sha256 text not null check (source_sha256 ~ '^[0-9a-f]{64}$'),
 artifact_ref text not null,
 primary key (rule_version_id)
);
create table rules.released_models (
 rule_version_id uuid not null references rules.release_manifests(rule_version_id),
 model_id uuid not null references rules.model_versions(model_id),
 primary key (rule_version_id,model_id)
);
create index released_models85 on rules.released_models(model_id);

create function rules.protect85() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if tg_op='INSERT' and tg_table_name in ('release_manifests','released_models') and
    current_user=pg_get_userbyid((select relowner from pg_class where oid=tg_relid))
    and pg_trigger_depth()>1 then return new; end if;
 if tg_op='TRUNCATE' or tg_table_name in ('release_manifests','released_models') then
   raise exception 'BR85: immutable manifest or forbidden truncate';
 end if;
 if current_setting('transaction_isolation')<>'serializable' then
   raise exception 'BR85: serializable model write required';
 end if;
 if tg_table_name='bindings' then
   if exists(select from product.rule_release_events
     where rule_version_id in (old.rule_version_id,new.rule_version_id)) then
     raise exception 'BR85: released binding';
   end if;
 elsif exists(select from rules.released_models
     where model_id in (old.model_id,new.model_id)) then
   raise exception 'BR85: released model';
 end if;
 return case when tg_op='DELETE' then old else new end;
end;
$$;

do $models$
declare rel regclass;
begin
 for rel in select oid from pg_catalog.pg_class
   where relnamespace='rules'::regnamespace and relkind='r'
 loop
   execute format('create trigger no_truncate85 before truncate on %s for each statement execute function rules.protect85()',rel);
   execute format('create trigger protect85 before %s on %s for each row execute function rules.protect85()',
     'insert or update or delete', rel);
 end loop;
end;
$models$;

-- UNION (not UNION ALL) bounds reachability even on cyclic drafts.
create function rules.closure85(root_id uuid) returns uuid[]
language plpgsql set search_path=pg_catalog as $$
declare ids uuid[];
begin
 with recursive calls(src,dst) as (
   select root_id,root_id
   union
   select c.model_id,c.callee_id from calls p join rules.model_calls c on c.model_id=p.dst
 )
 select array_agg(distinct dst order by dst) into ids from calls;
 if exists(
   with recursive paths(src,dst) as (
     select model_id,callee_id from rules.model_calls where model_id=any(ids)
     union
     select p.src,c.callee_id from paths p join rules.model_calls c on c.model_id=p.dst
   ) select from paths where src=dst
 ) then raise exception 'BR85: model cycle'; end if;
 if exists(
   with recursive edges(m,src,dst) as (
     select model_id,node_code,operand_code from rules.arguments where model_id=any(ids)
     union all select model_id,node_code,condition_code from rules.decision_rows where model_id=any(ids)
     union all select model_id,node_code,result_code from rules.decision_rows where model_id=any(ids)
     union all select model_id,node_code,argument_code from rules.call_arguments where model_id=any(ids)
     union all select model_id,node_code,input_code from rules.row_fields where model_id=any(ids)
   ), paths(m,src,dst) as (
     select * from edges
     union
     select p.m,p.src,e.dst from paths p join edges e on (e.m,e.src)=(p.m,p.dst)
   ) select from paths where src=dst
 ) then raise exception 'BR85: node cycle'; end if;
 if exists(select from rules.model_versions m where model_id=any(ids) and
    (language_version<>'CORE-2' or not exists(select from rules.outputs o where o.model_id=m.model_id)))
 or exists(
   select from rules.nodes n
   left join rules.input_nodes i using(model_id,node_code)
   left join rules.constants c using(model_id,node_code)
   left join rules.operations o using(model_id,node_code)
   left join rules.decision_tables d using(model_id,node_code)
   left join rules.row_fields f using(model_id,node_code)
   left join rules.model_calls l using(model_id,node_code)
   where n.model_id=any(ids) and num_nonnulls(i.node_code,c.node_code,o.node_code,d.node_code,f.node_code,l.node_code)<>1
 ) then raise exception 'BR85: language, output or node subtype'; end if;
 if exists(select from rules.operations o where o.model_id=any(ids) and (
    operator_code not in ('ADD','SUB','MUL','DIV','ROUND','MIN','MAX','LT','GE','EQ','CONTAINS','DAYS',
      'MONTHS','HOURS','FILTER','SUM','COUNT_DISTINCT','EXISTS','GROUP_BY','GROUP_TOTAL','WINDOW_HOURS')
    or (select array_agg(position_no order by position_no) from rules.arguments a
        where (a.model_id,a.node_code)=(o.model_id,o.node_code)) is distinct from
       case when operator_code='WINDOW_HOURS' then array[1,2,3] else array[1,2] end))
 or exists(select from rules.decision_tables d where d.model_id=any(ids) and not exists(
    select from rules.decision_rows r where (r.model_id,r.node_code)=(d.model_id,d.node_code)))
 or exists(select from rules.model_calls c where c.model_id=any(ids) and
   (select array_agg(parameter_code order by parameter_code) from rules.call_arguments a
    where (a.model_id,a.node_code)=(c.model_id,c.node_code)) is distinct from
   (select array_agg(node_code order by node_code) from rules.input_nodes i where i.model_id=c.callee_id))
 or exists(select from rules.input_nodes i where i.model_id=any(ids) and
    (i.value_type='BENEFIT_ROWS')<>exists(select from rules.benefit_inputs b
     where (b.model_id,b.node_code)=(i.model_id,i.node_code)))
 or exists(select from rules.row_fields f join rules.input_nodes i on (i.model_id,i.node_code)=(f.model_id,f.input_code)
    where f.model_id=any(ids) and i.value_type not in ('ROWS','BENEFIT_ROWS'))
 or exists(select from rules.constants c where c.model_id=any(ids) and (
   (value_type in ('MONEY','NUMBER') and literal_value !~ '^[+-]?[0-9]+([.][0-9]+)?$')
   or (value_type='BOOLEAN' and literal_value not in ('true','false'))
   or (value_type='DATE' and (literal_value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' or not pg_input_is_valid(literal_value,'date')))))
 then raise exception 'BR85: invalid expression or parameter contract'; end if;
 return ids;
end;
$$;

-- Preview for the approval service. Recompute against the committing transaction.
create function rules.proposal85(k uuid,proof uuid,actor text) returns jsonb
language plpgsql set search_path=pg_catalog set timezone='UTC' set datestyle='ISO, YMD' as $$
declare root_id uuid; ids uuid[]; tab text; rows_json jsonb; source_doc jsonb; package jsonb;
begin
 select model_id into root_id from rules.bindings where rule_version_id=k;
 if not found then raise exception 'BR85: missing benefit model binding'; end if;
 ids:=rules.closure85(root_id);
 source_doc:=jsonb_build_object('root',root_id,'format','CORE-2/PG18-v1');
 foreach tab in array array['model_versions','nodes','input_nodes','benefit_inputs','constants','operations',
   'arguments','decision_tables','decision_rows','outputs','row_fields','model_calls','call_arguments','output_overrides']
 loop
   execute format('select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text collate "C")
                   from rules.%I t where model_id=any($1)',tab) into rows_json using ids;
   source_doc:=source_doc||jsonb_build_object(tab,rows_json);
 end loop;
 package:=jsonb_build_object('rule',k,'evidence',proof,'publisher',actor,'models',ids,
   'source_sha256',encode(sha256(convert_to(source_doc::text,'UTF8')),'hex'),
   'artifact_ref',(select artifact_ref from product.calculation_rule_versions where rule_version_id=k),
   'outcomes',(select jsonb_agg(o order by o.criterion_ref collate "C",o.result_code collate "C")
      from product.benefit_criteria b join product.criterion_outcomes o using(criterion_ref) where b.rule_version_id=k));
 foreach tab in array array['product.calculation_rule_versions','product.benefit_rules','product.award_requirements',
   'product.rule_benefit_inputs','product.benefit_criteria','product.rule_modifiers','product.benefit_coordination_rules',
   'product.required_reviews','product.rule_fact_inputs','product.pc_rule_requirements','liability.mortgage_rules',
   'product.deductible_options','product.deductible_sections']
 loop
   if to_regclass(tab) is not null then
     execute format('select jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text collate "C")
                     from %s t where rule_version_id=$1',to_regclass(tab)) into rows_json using k;
     package:=package||jsonb_build_object(tab,rows_json);
   end if;
 end loop;
 return package;
end;
$$;

-- Only the release trigger writes the manifest and its normalized dependencies.
create function rules.publish85() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare packet jsonb;
begin
 if new.event_kind<>'PUBLISH' or not exists(
   select from product.benefit_rules where rule_version_id=new.rule_version_id) then return new; end if;
 packet:=rules.proposal85(new.rule_version_id,new.evidence_id,new.actor_ref);
 perform claim.require_approval84('RELEASE',new.rule_version_id,packet);
 insert into rules.release_manifests(rule_version_id,source_sha256,artifact_ref)
 values(new.rule_version_id,packet->>'source_sha256',packet->>'artifact_ref');
 insert into rules.released_models(rule_version_id,model_id)
 select new.rule_version_id,m::uuid from jsonb_array_elements_text(packet->'models') m;
 return new;
end;
$$;
revoke all on function rules.publish85() from public;
create trigger release85 after insert on product.rule_release_events for each row execute function rules.publish85();


```

### 寫入規則內容

本段包含彼此隔離的多份模型版本。重複插入相同版本應被鍵擋下。

```sql
insert into rules.model_versions (model_id, model_code, version_code, language_version) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'OUTPATIENT', '2', 'CORE-2'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'DEATH', '1', 'CORE-2'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'SHARE', '1', 'CORE-2'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'NET', '1', 'CORE-2'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'QUAKE', '1', 'CORE-2');

insert into rules.nodes (model_id, node_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'expenses'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'payments'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'history'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'policy_year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'days'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'zero'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'max_count'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'd1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'd2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cap'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'always'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'duplicate'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'exhausted'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'ok'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'deductible'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'paid_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'case_key'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'annual'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'prior'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'original'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'paid_amount'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'qualified'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'other'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'service_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'self_paid'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'on_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day_costs'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cost'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'already'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'full'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'known_plan'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'reason'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'offset'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'net'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'limit'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'bounded'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'positive'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'allowed'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'amount'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'receipts'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'insured'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'amount'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'owner'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'value'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'match'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'selected'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'total'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'pay'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'contracts'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'own'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'limit'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'rank'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'at'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'face'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'earlier'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'equal'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'prev'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'tier'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'used'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pool'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'zero'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'remain'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'available'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'weight'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'portion'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pay'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'loss'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'ratio'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'deduct'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'zero'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'scaled'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'net'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'pay'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'events'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'ratio'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'deduct'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'when'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'loss'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'span'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'group_loss'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'pay'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'by_time'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'separate');

insert into rules.input_nodes (model_id, node_code, source_code, value_type) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'expenses', 'EXPENSES', 'ROWS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'payments', 'OTHER_PAYMENTS', 'ROWS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'history', 'HISTORY', 'ROWS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'policy_year', 'POLICY_YEAR', 'CODE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'day', 'PROCEDURE_DAY', 'DATE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'days', 'PAID_PROCEDURES', 'BENEFIT_ROWS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan', 'PLAN_CODE', 'CODE'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'receipts', 'RECEIPTS', 'ROWS'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'insured', 'INSURED', 'CODE'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'amount', 'AMOUNT', 'MONEY'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'contracts', 'CONTRACTS', 'ROWS'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'own', 'OWN', 'MONEY'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'limit', 'LIMIT', 'MONEY'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'rank', 'RANK', 'INSTANT'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'loss', 'LOSS', 'MONEY'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'ratio', 'RATIO', 'NUMBER'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'deduct', 'DEDUCT', 'MONEY'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'events', 'EVENTS', 'ROWS'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'ratio', 'RATIO', 'NUMBER'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'deduct', 'DEDUCT', 'MONEY');

insert into rules.benefit_inputs (model_id, node_code, benefit_code, provision_ref) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'days', 'INPATIENT', '8.3.8'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'days', 'INPATIENT', '8.3.9');

insert into rules.constants (model_id, node_code, value_type, literal_value) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'zero', 'MONEY', '0'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'max_count', 'NUMBER', '6'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan1', 'CODE', 'P1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan2', 'CODE', 'P2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'd1', 'MONEY', '15000'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'd2', 'MONEY', '20000'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cap', 'MONEY', '25000'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'always', 'BOOLEAN', 'true'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'duplicate', 'CODE', 'COVERED_ELSEWHERE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'exhausted', 'CODE', 'COUNT_LIMIT'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'ok', 'CODE', 'PROCEED'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'zero', 'MONEY', '0'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'zero', 'MONEY', '0'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'span', 'NUMBER', '72');

insert into rules.operations (model_id, node_code, operator_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p1', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p2', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_year', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'annual', 'FILTER'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'prior', 'COUNT_DISTINCT'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'qualified', 'FILTER'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'other', 'SUM'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'on_day', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day_costs', 'FILTER'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cost', 'SUM'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'already', 'EXISTS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'full', 'GE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'known_plan', 'GE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'offset', 'MAX'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'net', 'SUB'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'limit', 'SUB'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'bounded', 'MIN'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'positive', 'MAX'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'allowed', 'EQ'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'match', 'EQ'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'selected', 'FILTER'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'total', 'SUM'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'pay', 'SUB'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'earlier', 'LT'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'equal', 'EQ'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'prev', 'FILTER'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'tier', 'FILTER'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'used', 'SUM'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pool', 'SUM'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'remain', 'SUB'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'available', 'MAX'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'weight', 'DIV'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'portion', 'MUL'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pay', 'MIN'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'scaled', 'MUL'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'net', 'SUB'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'pay', 'MAX'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups', 'WINDOW_HOURS'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'group_loss', 'SUM'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'pay', 'GROUP_TOTAL'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'by_time', 'GROUP_BY'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'separate', 'GROUP_TOTAL');

insert into rules.arguments (model_id, node_code, position_no, operand_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p1', 1, 'plan'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p1', 2, 'plan1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p2', 1, 'plan'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p2', 2, 'plan2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day', 1, 'paid_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day', 2, 'day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_year', 1, 'year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_year', 2, 'policy_year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'annual', 1, 'history'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'annual', 2, 'same_year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'prior', 1, 'annual'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'prior', 2, 'case_key'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'qualified', 1, 'payments'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'qualified', 2, 'original'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'other', 1, 'qualified'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'other', 2, 'paid_amount'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'on_day', 1, 'service_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'on_day', 2, 'day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day_costs', 1, 'expenses'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day_costs', 2, 'on_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cost', 1, 'same_day_costs'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cost', 2, 'self_paid'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'already', 1, 'days'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'already', 2, 'same_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'full', 1, 'prior'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'full', 2, 'max_count'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'known_plan', 1, 'deductible'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'known_plan', 2, 'zero'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'offset', 1, 'deductible'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'offset', 2, 'other'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'net', 1, 'cost'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'net', 2, 'offset'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'limit', 1, 'cap'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'limit', 2, 'deductible'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'bounded', 1, 'net'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'bounded', 2, 'limit'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'positive', 1, 'zero'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'positive', 2, 'bounded'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'allowed', 1, 'reason'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'allowed', 2, 'ok'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'match', 1, 'owner'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'match', 2, 'insured'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'selected', 1, 'receipts'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'selected', 2, 'match'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'total', 1, 'selected'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'total', 2, 'value'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'pay', 1, 'amount'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'pay', 2, 'total'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'earlier', 1, 'at'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'earlier', 2, 'rank'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'equal', 1, 'at'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'equal', 2, 'rank'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'prev', 1, 'contracts'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'prev', 2, 'earlier'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'tier', 1, 'contracts'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'tier', 2, 'equal'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'used', 1, 'prev'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'used', 2, 'face'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pool', 1, 'tier'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pool', 2, 'face'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'remain', 1, 'limit'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'remain', 2, 'used'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'available', 1, 'zero'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'available', 2, 'remain'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'weight', 1, 'own'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'weight', 2, 'pool'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'portion', 1, 'available'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'portion', 2, 'weight'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pay', 1, 'own'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pay', 2, 'portion'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'scaled', 1, 'loss'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'scaled', 2, 'ratio'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'net', 1, 'scaled'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'net', 2, 'deduct'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'pay', 1, 'zero'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'pay', 2, 'net'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups', 1, 'events'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups', 2, 'when'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups', 3, 'span'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'group_loss', 1, 'events'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'group_loss', 2, 'loss'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'pay', 1, 'groups'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'pay', 2, 'per_event'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'by_time', 1, 'events'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'by_time', 2, 'when'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'separate', 1, 'by_time'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'separate', 2, 'per_event');

insert into rules.decision_tables (model_id, node_code, hit_policy) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'deductible', 'UNIQUE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen', 'FIRST'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'reason', 'UNIQUE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'amount', 'FIRST');

insert into rules.decision_rows (model_id, node_code, row_no, condition_code, result_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'deductible', 10, 'p1', 'd1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'deductible', 20, 'p2', 'd2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen', 10, 'already', 'duplicate'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen', 20, 'full', 'exhausted'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen', 30, 'always', 'ok'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'reason', 10, 'known_plan', 'screen'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'amount', 10, 'allowed', 'positive'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'amount', 20, 'always', 'zero');

insert into rules.outputs (model_id, output_code, node_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'PAYABLE', 'amount'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'ROUTING_REASON', 'reason'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'PAYABLE', 'pay'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'PAYABLE', 'pay'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'PAYABLE', 'pay'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'PAYABLE', 'pay');

insert into rules.row_fields (model_id, node_code, input_code, field_code, value_type) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'paid_day', 'days', 'day', 'DATE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'year', 'history', 'year', 'CODE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'case_key', 'history', 'case_key', 'CODE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'original', 'payments', 'original', 'BOOLEAN'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'paid_amount', 'payments', 'amount', 'MONEY'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'service_day', 'expenses', 'day', 'DATE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'self_paid', 'expenses', 'self_paid', 'MONEY'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'owner', 'receipts', 'recipient', 'CODE'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'value', 'receipts', 'amount', 'MONEY'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'at', 'contracts', 'at', 'INSTANT'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'face', 'contracts', 'face', 'MONEY'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'when', 'events', 'when', 'INSTANT'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'loss', 'events', 'loss', 'MONEY');

insert into rules.model_calls (model_id, node_code, callee_id, output_code) values
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event', '6bb82f1a-d1a3-553b-b90e-99a25921e360', 'PAYABLE');

insert into rules.call_arguments (model_id, node_code, parameter_code, argument_code) values
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event', 'loss', 'group_loss'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event', 'ratio', 'ratio'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event', 'deduct', 'deduct');

insert into rules.output_overrides (model_id, output_code, modifier_id, priority_no, replacement_code) values
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'PAYABLE', '7d58bab7-172e-510e-b465-87173d484e63', 10, 'separate');
insert into rules.model_versions values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'RATE', '1', 'CORE-2');
insert into rules.nodes values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'surgery'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'a'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'b'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'r1'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'r2'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'label'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ca'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'cb'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'rate');
insert into rules.input_nodes values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'surgery', 'SURGERY', 'CODE');
insert into rules.constants values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'a', 'CODE', 'APPENDIX'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'b', 'CODE', 'GALLBLADDER'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'r1', 'NUMBER', '0.58'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'r2', 'NUMBER', '0.82'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'label', 'CODE', 'RATE');
insert into rules.operations values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ca', 'EQ'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'cb', 'EQ');
insert into rules.arguments values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ca', 1, 'surgery'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ca', 2, 'a'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'cb', 1, 'surgery'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'cb', 2, 'b');
insert into rules.decision_tables values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'rate', 'UNIQUE');
insert into rules.decision_rows values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'rate', 10, 'ca', 'r1'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'rate', 20, 'cb', 'r2');
insert into rules.outputs values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'PAYABLE', 'rate'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ROUTING_REASON', 'label');

insert into rules.model_versions values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'SURGERY', '1', 'CORE-2');
insert into rules.nodes values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'surgery'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cost'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'a'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'b'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'r1'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'r2'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cap'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'factor'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'top'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'label'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ca'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cb'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'limit'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'base'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'amount'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'pay'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'rate');
insert into rules.input_nodes values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'surgery', 'SURGERY', 'CODE'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cost', 'COST', 'MONEY');
insert into rules.constants values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'a', 'CODE', 'APPENDIX'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'b', 'CODE', 'GALLBLADDER'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'r1', 'NUMBER', '0.58'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'r2', 'NUMBER', '0.82'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cap', 'MONEY', '5000'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'factor', 'NUMBER', '0.30'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'top', 'MONEY', '1500'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'label', 'CODE', 'SURGERY');
insert into rules.operations values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ca', 'EQ'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cb', 'EQ'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'limit', 'MUL'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'base', 'MIN'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'amount', 'MUL'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'pay', 'MIN');
insert into rules.arguments values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ca', 1, 'surgery'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ca', 2, 'a'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cb', 1, 'surgery'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cb', 2, 'b'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'limit', 1, 'cap'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'limit', 2, 'rate'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'base', 1, 'cost'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'base', 2, 'limit'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'amount', 1, 'base'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'amount', 2, 'factor'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'pay', 1, 'top'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'pay', 2, 'amount');
insert into rules.decision_tables values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'rate', 'UNIQUE');
insert into rules.decision_rows values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'rate', 10, 'ca', 'r1'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'rate', 20, 'cb', 'r2');
insert into rules.outputs values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'PAYABLE', 'pay'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ROUTING_REASON', 'label');

insert into rules.model_versions values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'READMIT', '1', 'CORE-2');
insert into rules.nodes values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'start'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'end'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'hospital_a'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'hospital_b'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'bound'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'no'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'yes'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'label'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'gap'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'within'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'same'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'merge');
insert into rules.input_nodes values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'start', 'START', 'DATE'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'end', 'END', 'DATE'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'hospital_a', 'HOSPITAL_A', 'CODE'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'hospital_b', 'HOSPITAL_B', 'CODE');
insert into rules.constants values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'bound', 'NUMBER', '14'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'no', 'BOOLEAN', 'false'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'yes', 'BOOLEAN', 'true'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'label', 'CODE', 'READMIT');
insert into rules.operations values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'gap', 'DAYS'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'within', 'GE'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'same', 'EQ');
insert into rules.arguments values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'gap', 1, 'start'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'gap', 2, 'end'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'within', 1, 'bound'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'within', 2, 'gap'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'same', 1, 'hospital_a'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'same', 2, 'hospital_b');
insert into rules.decision_tables values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'merge', 'FIRST');
insert into rules.decision_rows values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'merge', 10, 'same', 'within'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'merge', 20, 'yes', 'no');
insert into rules.outputs values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'PAYABLE', 'merge'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'ROUTING_REASON', 'label');

```

### 將商品給付綁定至已驗證的模型

以 PostgreSQL 預備語句示範，$1 為目標給付規則版本 UUID，先由商品服務核對商品及條款，實際執行另由該服務處理。

```sql
prepare bind_model(uuid) as
insert into rules.bindings (rule_version_id,model_id)
values ($1,'aab556d9-17d9-471f-830a-30ae6851ff52');
```

## 6　如何讀回與執行

### 選版與資料介面

依商品、條款、給付與效期選出核心規則版，再用 bindings 找模型。從 outputs 取具名入口，所有運算都在指定 model_id 下解析。模型版、語言版及本文版次各自獨立。原始 CORE-1 歷史包沿用原引擎。本文的 CORE-2 範例是新內容快照，不可直接用來覆寫已發布的舊包。

|資料來源|提供者交付|決策模型處理|
|---|---|---|
|EXPENSES|同案、屬於約定費用類別的逐行自付額及服務日|依手術日篩選加總，排除其他日期|
|PAID_PROCEDURES|同標的、適用事故內已給付的手術行。含實際來源給付、款次及手術日期|由 benefit_inputs 讀取給付與款次配對，再比較目標手術日期。若款次設定全缺則停止，傳空集合代表已查無|
|HISTORY|同投保項次已給付的門診手術，排除本次並保留有效版本。含保單年度和給付事件鍵|限定年度，按事件鍵去重計次，六次為上限|
|OTHER_PAYMENTS|與本次費用可勾稽的他保實支付款行，逐行有正本標記及金額|依正本條件篩選，加總後與自負額取大|
|RECEIPTS|同事故的有效失能受領分項，保留受領人及分項識別|先按受領人篩選再加總。同日分兩次受領保留兩列|
|CONTRACTS|適用個人的喪葬承保項目及要保時點，含本契約|區分先順位、同順位，扣除先順位後按同組保額分攤。示例限先順位可全額給付、可比較的要保時點與同幣別|
|EVENTS|已依標的、承保危險與契約適用範圍篩選的災損行|按時間分組，逐組合計損失，再呼叫 NET 進行比例計算與扣減|

每個集合必須有穩定的 id。欄位引用以集合輸入鍵及 field_code 限定名稱，禁止跨集合隨意拼接。行鍵重複、必要資料缺失、無法判定是否同一事故時不得推定為零。資料供應端仍須驗證身分、條款版本歸屬、事實真實性、時點及原始資料完整性。完整的手術分類、受領反轉、保單年度推導及跨幣轉換不在這些片段內。

### 運算語意

|運算|求值規則|
|---|---|
|ADD、SUB、MUL、DIV、MIN、MAX|定點金額與十進位比例運算，除零停止。不同幣別應先換算。加減及比較需同單位。除法使用 Decimal 上下文，金額與比例的乘積保留至明確取整|
|ROUND|第二引數為小數位數 0–10，範例使用 ROUND_HALF_UP。商品另有規定須改用核准的取整策略|
|DATE、INSTANT|前者為曆日，後者須帶時區，標準化至 UTC。DAYS 以左日減右日。HOURS 以經過時間換算，MONTHS 按曆月移動，超過月底取月底|
|EQ、GE、LT、CONTAINS|同型比較或集合成員測試，產出布林值|
|FILTER、EXISTS|第一引數是集合，第二引數在每列求值為布林。分別傳回選中的列、是否至少一列成立|
|SUM、COUNT_DISTINCT|在每列計算第二引數後加總或計算不同值數量，已知空集合回零|
|GROUP_BY、WINDOW_HOURS|按欄值分組，或以每組最早時刻為錨點排序分窗。範例假設左閉右開，恰滿 72 小時另起新組。此邊界與多次事件錨點須由商品主管確認|
|GROUP_TOTAL|每組將原集合限縮至組內列，對第二引數求值後相加|
|FIRST、UNIQUE|按列號取第一個成立結果，或要求恰一列成立。沒有命中、命中衝突或缺值要停止自動決定。僅求值被選結果|

### 共用與批註

QUAKE 由 GROUP_TOTAL 對每組呼叫 NET。三個參數逐列綁至損失、比例及自負額。同模型的直接節點引用不跨版。子規則僅取得明示的輸入，入口由 callee_id 與 output_code 一起決定。批註只替換指定的公開輸出，不自動傳入子模型。若金額及理由都改變，應同時設定兩個輸出並一起驗收。

呼叫方須由 product.rule_modifiers 取得可用清單，核對實際投保批註與生效期間，再傳入 permitted 與 active。未授權批註或同順位衝突均停止。示範以虛構批註「改按相同時刻分組」驗證覆寫及優先序，不代表原地震條款有此約定。批註鍵為範例值，正式寫入須改用核心已存在的批註條款版本。

### 發布與遷移限制

從原 11 表升級時保留既有模型與綁定，更新 input_nodes 的型別限制，再新增上述四張關係。本文 DDL 供空白擴充建置。發布前必須驗整張圖及所有被呼叫版本的遞迴、參數型別、欄位作用域、單位、表列結果型別、批註有效性與跨給付環。發布後凍結所有子列和編譯摘要，從舊版複製成新版修改。資料庫檢查節點唯一子型、參數集合、運算引數與兩層循環，並在 PUBLISH 驗證獨立簽核。語意型別推導、跨商品依賴與成品查驗仍由發布服務負責。

**BR-85 發布紀錄**　`release_manifests` 以 `rule_version_id` 連到綁定，保存規則來源 `source_sha256` 與編譯成品 `artifact_ref`。`released_models` 以 `(rule_version_id, model_id)` 凍結根模型及所有直接、間接呼叫的子模型。撤回後保留這兩張表。覆寫與更正使用新版本。

<a id="test"></a>
## 7　條款回歸與測試

按原 [v0.1.6 反驗基線](https://github.com/Xing00000/claims-convergence-core/blob/6b80eae4944a432897b370c5d32efc539e4d1563/claims_rule_definitions.md) 的缺口重建規則。下列結果由同一個解譯器讀取 8 個模型的 INSERT。外部目錄、契約及輸入事實由測試向量提供，未連線資料庫。

|模型與條款片段|實際試算結果|
|---|---|
|OUTPATIENT　全鑫第 8、9 條|符合 8.3.9 的同日給付得 0。只移除該款次設定、原始付款不動，得 5,000。刪光來源設定停止。年度同案重複行不重算。未知計劃即使次數已滿仍停止|
|[RATE、SURGERY　綜合住院第 12 條及附表](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L158)|闌尾及膽囊切除上限比例 58%、82%，療養金 870、1,230。膽囊手術實支降為 2,000 則為 600。假設以本次依約算出的手術給付為基礎|
|[READMIT　全鑫第 11 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L215-L219)|假定同病且日期正序，同院 14 日合併、15 日不合併，換院第 10 日不合併|
|[DEATH　旅行業責任參考條款第 5 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L38-L47)|單位化死亡金 100，受領 0、10、10 加 20 時分別為 100、90、70，其他人受領排除|
|[SHARE　憶心相守第 16 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L225-L238)|餘額 80，A 保額 60。B 保額 40 從未出現、同時要保、較晚要保時，A 分別為 60、48、60。未測要保時間不詳及超額退費|
|[QUAKE、NET　商火地震附加條款第 2 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%9C%B0%E9%9C%87%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L8-L16)|損失 60、40，比例 80%，自負額 10。間隔 71 小時得 70，73 小時得 60。套示範批註後 71 小時得 60。未授權與同順位衝突均擋下|

<details>
<summary>展開 Python 參考解譯器與測試，需 pglast 8.9，在本檔所在目錄執行</summary>


```python
from pathlib import Path
from pglast import parse_sql
from datetime import date,datetime,timedelta,timezone
from calendar import monthrange
from decimal import Decimal as D,ROUND_HALF_UP
from collections import defaultdict
from operator import eq,ge,lt,add,sub,mul,truediv
import re
doc=Path('claims_rule_definitions.md').read_text()
sql=re.findall(chr(96)*3+r'sql\n([\s\S]*?)'+chr(96)*3,doc)
def load(text):
    result=defaultdict(lambda:defaultdict(list))
    for st in parse_sql(text):
        s=st.stmt
        for row in s.selectStmt.valuesLists:
            m,*values=[v.val.sval if hasattr(v.val,'sval') else v.val.ival for v in row]
            result[m][s.relation.relname].append(tuple(values))
    return result
def require(x,reason):
    if not x: raise ValueError(reason)
def checked(t,x):
    require(x is not None,'missing '+t)
    if t in ('MONEY','NUMBER'):
        require(type(x) in (int,D) and D(x).is_finite(),'decimal')
        return D(x)
    if t=='INSTANT':
        require(isinstance(x,datetime) and x.utcoffset() is not None,'offset')
        return x.astimezone(timezone.utc)
    require(type(x)=={'CODE':str,'BOOLEAN':bool,'DATE':date,'ROWS':list,
                      'BENEFIT_ROWS':list,'DATE_SET':set}[t],t)
    return x
def months(d,n):
    require(n==int(n),'months')
    y,m=divmod(d.year*12+d.month-1+int(n),12)
    return date(y,m+1,min(d.day,monthrange(y,m+1)[1]))
def rounded(x,k):
    require(k==int(k) and 0<=k<=10,'scale')
    return D(x).quantize(D(1).scaleb(-int(k)),rounding=ROUND_HALF_UP)
func={'ADD':add,'SUB':sub,'MUL':mul,'DIV':truediv,'ROUND':rounded,
      'MIN':min,'MAX':max,'LT':lt,'GE':ge,'EQ':eq,'CONTAINS':lambda x,y:y in x,
      'DAYS':lambda a,b:(a-b).days,'MONTHS':months,
      'HOURS':lambda a,b:D(str((a-b).total_seconds()))/3600}
fold={'FILTER','SUM','COUNT_DISTINCT','EXISTS','GROUP_BY','GROUP_TOTAL','WINDOW_HOURS'}
def evaluate(db,mid,ctx,output='PAYABLE',active=(),permitted=(),path=()):
    require(mid not in path and mid in db,'model cycle or missing model')
    r=db[mid]
    require(r['model_versions'][0][-1]=='CORE-2','language')
    def index(t):
        z={a[0]:a[1:] for a in r[t]}
        require(len(z)==len(r[t]),'duplicate key')
        return z
    def rows(t,n):return sorted(x[1:] for x in r[t] if x[0]==n)
    I,C,O,T,F,L,U=map(index,['input_nodes','constants','operations','decision_tables',
                             'row_fields','model_calls','outputs'])
    subtypes=[I,C,O,T,F,L]
    nodes=set(index('nodes'))
    require(nodes==set().union(*subtypes) and len(nodes)==sum(map(len,subtypes)),'subtypes')
    edges={n:[] for n in nodes}
    for n,(op,) in O.items():
        args=rows('arguments',n)
        require(op in func or op in fold,'unknown operator')
        require([i for i,_ in args]==list(range(1,4 if op=='WINDOW_HOURS' else 3)),'arity')
        edges[n]=[v for i,v in args]
    for n in T:
        require(rows('decision_rows',n),'empty decision')
        edges[n]=[v for _,a,b in rows('decision_rows',n) for v in (a,b)]
    for n,(cm,out) in L.items():
        require(cm in db and out in dict(db[cm]['outputs']),'unknown callee')
        args=rows('call_arguments',n)
        require({k for k,_ in args}=={e[0] for e in db[cm]['input_nodes']},'parameter set')
        edges[n]=[v for _,v in args]
    done=set()
    def visit(n,anc):
        require(n in nodes and n not in anc,'invalid edge or cycle')
        if n in done:return
        for v in edges[n]:visit(v,anc|{n})
        done.add(n)
    for n in nodes:visit(n,set())
    require(set(active)<=set(permitted),'unauthorized endorsement')
    replacement=sorted((rank,v) for mod,rank,v in rows('output_overrides',output) if mod in active)
    require(len({k for k,v in replacement})==len(replacement),'ambiguous override')
    root=replacement[0][1] if replacement else U[output][0]
    cache={}
    for n,(src,typ) in I.items():
        filters=set(rows('benefit_inputs',n))
        require(bool(filters)==(typ=='BENEFIT_ROWS'),'missing or incompatible benefit filters')
        x=checked(typ,ctx.get(src))
        if typ in ('ROWS','BENEFIT_ROWS'):
            require(len({checked('CODE',a['id']) for a in x})==len(x),'duplicate row')
            if filters:x=[a for a in x if (a['benefit'],a['provision']) in filters]
            x=(n,x)
        cache[n]=x
    def val(n,current,scope):
        def get(k):return val(k,current,scope)
        if n in I:return scope.get(n,cache[n])
        if n in F:
            source,key,t=F[n]
            return checked(t,current[source].get(key))
        if n in C:
            typ,x=C[n]
            if typ in ('NUMBER','MONEY'):return checked(typ,D(x))
            if typ=='BOOLEAN':return {'true':True,'false':False}[x]
            if typ=='DATE':return date.fromisoformat(x)
            return checked(typ,x)
        if n in L:
            cm,out=L[n]
            env={s:get(dict(rows('call_arguments',n))[p]) for p,s,t in db[cm]['input_nodes']}
            return evaluate(db,cm,env,out,path=path+(mid,))
        if n in T:
            hits=[]
            for _,cond,res in rows('decision_rows',n):
                if checked('BOOLEAN',get(cond)):
                    hits.append(res)
                    if T[n][0]=='FIRST':break
            require(len(hits)==1,'no unique hit')
            return get(hits[0])
        op=O[n][0];args=edges[n]
        if op in func:return func[op](*(get(k) for k in args))
        source,items=get(args[0])
        if op=='GROUP_TOTAL':
            return sum((val(args[1],current,scope|{source:(source,g)}) for g in items),D(0))
        pairs=[(val(args[1],current|{source:a},scope),a) for a in items]
        if op=='FILTER':return source,[a for v,a in pairs if checked('BOOLEAN',v)]
        if op=='EXISTS':return any(checked('BOOLEAN',v) for v,a in pairs)
        if op=='SUM':return sum((checked('NUMBER',v) for v,a in pairs),D(0))
        if op=='COUNT_DISTINCT':return D(len({v for v,a in pairs}))
        if op=='GROUP_BY':
            groups=defaultdict(list)
            for v,a in pairs:groups[v].append(a)
            return source,list(groups.values())
        span=get(args[2])
        require(span>0 and span==int(span),'window')
        groups=[]
        for instant,a in sorted(pairs,key=lambda p:p[0]):
            instant=checked('INSTANT',instant)
            if not groups or instant-anchor>=timedelta(hours=int(span)):
                anchor=instant
                groups.append([])
            groups[-1].append(a)
        return source,groups
    return val(root,{},{})

db=load(sql[1])
ids={r['model_versions'][0][0]:m for m,r in db.items()}
def run(name,**values):return evaluate(db,ids[name],values)


from copy import deepcopy
def reject(fn):
    try:fn()
    except (ValueError,KeyError,ArithmeticError):return
    raise AssertionError('expected rejection')
day=date(2026,1,10)
history=[dict(id=str(i),year='Y',case_key=str(i)) for i in range(5)]
paid=dict(id='t',day=day,benefit='INPATIENT',provision='8.3.9')
def expenses(x):return [dict(id='1',day=day,self_paid=x)]
base=dict(EXPENSES=expenses(20000),OTHER_PAYMENTS=[],HISTORY=history,POLICY_YEAR='Y',
          PROCEDURE_DAY=day,PAID_PROCEDURES=[],PLAN_CODE='P1')
def op(**x):return run('OUTPATIENT',**(base|x))
assert op()==5000
assert op(EXPENSES=expenses(20000)+[dict(id='2',day=day-timedelta(days=1),self_paid=9000)])==5000
assert run('RATE',SURGERY='APPENDIX')==D('0.58')
reject(lambda:op(PLAN_CODE='P3',PAID_PROCEDURES=[paid]))
assert op(PAID_PROCEDURES=[paid])==0
assert op(PAID_PROCEDURES=[paid|{'day':day-timedelta(days=1)}])==5000
assert op(PAID_PROCEDURES=[paid|{'provision':'8.3.7'}])==5000
assert op(HISTORY=history+[dict(id='6',year='Y',case_key='6')])==0
assert op(HISTORY=history+[dict(id='6',year='Y',case_key='1')])==5000
assert op(HISTORY=history+[dict(id='6',year='X',case_key='6')])==5000
assert op(PLAN_CODE='P2',EXPENSES=expenses(30000))==5000
assert op(EXPENSES=expenses(30000))==10000 and op(EXPENSES=expenses(10000))==0
assert op(OTHER_PAYMENTS=[dict(id='1',original=True,amount=18000),dict(id='2',original=False,amount=10000)])==2000
reject(lambda:op(PAID_PROCEDURES=None))
reject(lambda:op(PLAN_CODE='P3'))
reject(lambda:op(PAID_PROCEDURES=[paid,paid]))
mid=ids['OUTPATIENT']
temp=deepcopy(db)
temp[mid]['benefit_inputs']=[r for r in temp[mid]['benefit_inputs'] if r[-1]!='8.3.9']
assert evaluate(temp,mid,base|{'PAID_PROCEDURES':[paid]})==5000
temp[mid]['benefit_inputs']=[]
reject(lambda:evaluate(temp,mid,base))
assert run('SURGERY',SURGERY='APPENDIX',COST=5000)==870
assert run('SURGERY',SURGERY='GALLBLADDER',COST=5000)==1230
assert run('SURGERY',SURGERY='GALLBLADDER',COST=2000)==600
for gap,h,want in [(14,'A',True),(15,'A',False),(10,'B',False)]:
    assert run('READMIT',START=day+timedelta(days=gap),END=day,HOSPITAL_A='A',HOSPITAL_B=h)==want
for amounts,want in [([],100),([10],90),([10,20],70)]:
    items=[dict(id=str(i),recipient='A',amount=x,day=day) for i,x in enumerate(amounts)]
    assert run('DEATH',RECEIPTS=items+[dict(id='z',recipient='B',amount=5)],INSURED='A',AMOUNT=100)==want
ts=datetime(2026,1,10,tzinfo=timezone.utc)
for lag,want in [(None,60),(0,48),(1,60)]:
    items=[dict(id='p',at=ts-timedelta(days=1),face=20),dict(id='a',at=ts,face=60)]
    if lag!=None:items.append(dict(id='b',at=ts+timedelta(days=lag),face=40))
    assert run('SHARE',CONTRACTS=items,OWN=60,RANK=ts,LIMIT=100)==want
mod=db[ids['QUAKE']]['output_overrides'][0][1]
def quake(gap,*args):
    items=[dict(id='a',when=ts,loss=60),dict(id='b',when=ts+timedelta(hours=gap),loss=40)]
    return evaluate(db,ids['QUAKE'],dict(EVENTS=items,RATIO=D('0.8'),DEDUCT=10),'PAYABLE',*args)
assert quake(71)==70 and quake(73)==60
assert quake(71,[mod],[mod])==60 and quake(0,[mod],[mod])==70
reject(lambda:quake(71,[mod],[]))
temp=deepcopy(db)
qid=ids['QUAKE']
temp[qid]['output_overrides'].append(('PAYABLE','B',20,'pay'))
qctx=dict(EVENTS=[dict(id='a',when=ts,loss=60),dict(id='b',when=ts+timedelta(hours=71),loss=40)],
          RATIO=D('0.8'),DEDUCT=10)
assert evaluate(temp,qid,qctx,'PAYABLE',[mod,'B'],[mod,'B'])==60
temp[qid]['output_overrides'][-1]=('PAYABLE','B',10,'pay')
reject(lambda:evaluate(temp,qid,qctx,'PAYABLE',[mod,'B'],[mod,'B']))
temp=deepcopy(db)
temp[ids['NET']]['operations'][0]=('scaled','UNKNOWN')
reject(lambda:evaluate(temp,qid,qctx))
assert months(date(2024,1,31),1)==date(2024,2,29)
assert rounded(D('1.235'),2)==D('1.24')
assert func['HOURS'](ts+timedelta(minutes=90),ts)==D('1.5')
assert func['ADD'](D('1.1'),D('2.2'))==D('3.3')
reject(lambda:func['DIV'](D(1),D(0)))
print('CORE-2 checks passed',len(db),'models')


```

</details>

<a id="service84"></a>

## BR-84　服務計算契約

每個商品給付按審理單元、條款版本、事由及理算批次分別執行。規則引擎先固定資料版本與採用日，再輸出理算明細及建議結果。人工調整另列依據，覆核採用的最終試算必須包括該調整。服務先分配識別與組好完整結果，驗證通過才提交。服務算法見 [br84.py](services/br84.py)，資料庫另有獨立驗算。

|執行者|必要輸入與輸出|拒絕或轉人工的條件|
|---|---|---|
|理算引擎|`award` 取已核實的保額、倍率、精度及有效前項。輸出 `award_cap`、協調後金額與審核方向|前項跨幣且無合法換算、來源缺漏、超過上限、取高模式有多個未消歧前項|
|費用認列|`fx` 依憑證原幣、匯率日及證據換算。原幣認列與案件幣換算額分存，他保分攤仍須逐行處理|缺來源、換算後零額、任一幣別超額|
|權利分配|`split` 先用有理數核對總比例，依最小貨幣單位分配尾差，同餘數按受益人 UUID 升序。指定與核定均保存同一順位最簡共同分母|成員為零額、比例合計錯誤、分母溢位、未獲授權的改派|
|抵押權服務|`mortgage` 查證代繳期限與未償額，按順位逐筆清償。`proof` 以條款時區的當地日判斷交證期限|缺必要證據、同順位需比例分配、欠費且未在期限內代繳不能優先清償|
|準備金服務|按交易幣、準備金幣、案件幣依序呼叫 `fx`，每一異幣段獨立取整與留證|來源、方向、幣別、匯率日期或授權不合|
|理賠請款服務|先按分配拆本金及利息，每個非零部分先產生對外 UUIDv4。`payment` 以分配鍵與款項類別為輸入，按 FX-POSITIVE-1 驗算正額、逐行上下整及整單金額|來源不符、少匯、換算後出現零額行、撤銷後仍沿用舊受領人|

`reconcile` 比對由權責服務依原始輸入算出的完整結果與待提交結果。以一百萬元按 3/5、2/5 為例，50 萬及 50 萬雖然合計正確，分配服務仍須拒絕。條款服務不得以提交者自報的上限或匯率當成獨立驗算。只有簽核完成的輸出可以交給具寫入權限的服務帳號。服務中斷、輸入版本改變或重試內容不一致時，停止提交並重新取得依據。冪等重送沿用原明細鍵。

`run_archives` 封存理算時點的規則、引擎、輸入和輸出摘要。後續分配與付款各自使用不可變業務鍵及證據，不會改動原始理算。重播先比對原始輸出，再以更正後的輸入另開批次。資料庫中的金額合計與差額僅用來發現不一致、超付及重複入帳。
