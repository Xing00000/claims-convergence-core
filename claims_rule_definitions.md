# 理賠規則定義 ERD｜v0.1.6

本版新增規則定義、決策表、公式與商品綁定。相容於 v0.1.6 [通用核心](./insurance_claims_v0_1_6.md)及[壽險精簡核心](./life_claims_simple_v0_1_6.md)。範例模型的內容版次獨立管理。執行紀錄另見[執行來源及重播](./claims_rule_engine_review.md)。

**這份設計讓規則作者直接在資料表定義可執行的決策。** 一筆規則列指定條件與結果。條件、公式和子決策都能重複引用。修改金額只換參數資料，改優先順序只換規則列，新增既有運算子可組成的公式只增節點與引數。正式修改建立新模型版本。

[看規則怎麼存](#example) · [ERD](#erd) · [資料字典](#dict) · [建表及規則範例](#sql) · [靜態試算](#test)

<a id="example"></a>
## 1　先看一條真正存得下來的規則

依富邦人壽全鑫一年期住院醫療健康保險附約的 [住院給付涵蓋範圍](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L137-L147)、[門診手術算法](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L156)、[重複給付與次數](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L171-L183)及[計劃別附表](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L389-L399)，取健保身分門診手術片段。假定已符合手術資格、費用分類及其他前置條件，另由後續決策處理同場同部位互斥及年度總額。這不是整張保單的自動核賠結論。

|決策表|命中策略|順序|條件節點|結果節點|保險意義|
|---|---|---:|---|---|---|
|deductible|UNIQUE|10|p1|d1|計劃 1 自負額 15,000|
|deductible|UNIQUE|20|p2|d2|計劃 2 自負額 20,000|
|reason|FIRST|10|already|duplicate|同日門診手術已依第 8 條第 3 項第 8 或 9 款給付|
|reason|FIRST|20|full|exhausted|該保單年度已給付六次|
|reason|FIRST|30|always|ok|進入金額試算|
|amount|FIRST|10|allowed|positive|取經扣抵且受限額限制的金額|
|amount|FIRST|20|always|zero|前置限制命中，這個片段給付零元|

兩項限制同時成立時先列重複給付理由，為範例的顯示順序假設。兩項皆使金額為零。PROCEED 僅表示可進入金額公式，費用未超過自負額時仍會得到零。

**公式由資料列組成。** 下表的第 1、2 引數實際各存一行，位置決定扣減方向。

|節點|基本運算|第 1 引數|第 2 引數|
|---|---|---|---|
|already|CONTAINS|days|day|
|full|GE|prior|max_count|
|offset|MAX|deductible|other|
|net|SUB|cost|offset|
|limit|SUB|cap|deductible|
|bounded|MIN|net|limit|
|positive|MAX|zero|bounded|

以計劃 1、費用 20,000、無其他正本實支、年度已給付五次為例，淨費用 5,000，扣自負額後的限額 10,000，應計 5,000。若同日手術已由指定款次給付，命中第一列，金額為 0。上一筆住院決定的總額不參與比較。

## 2　設計邊界

- **BR-01　版本。** 模型可供多個商品重用。模型版以 UUID 識別，模型代碼與內容版次另設唯一鍵。商品效期、條款版、給付類別沿用核心 product.benefit_rules 及 product.calculation_rule_versions。保單不增加版本。
- **BR-02　運算。** 一個模型內每個節點代碼唯一。節點恰為輸入、常數、運算或決策表其中一種。所有內部邊以模型版加節點代碼參照，禁止跨版混用。引數和規則列分別表達有序運算及業務決策。
- **BR-03　資料。** 輸入只定義取值介面。跨給付輸入從允許的來源給付及款次取聯集。每個來源款次相對於該次綁定所解析的來源條款版，無法唯一解析就停止發布。商品的來源給付代碼須能映射至契約項次，避免誤用不同附約。常數每列一個有型別值，多計劃與級距由決策表選出。
- **BR-04　輸出。** 每份模型可公開多個入口，同一核心給付規則版本綁定一份完整模型。共享子公式以同版節點引用。獨立發布的其他給付經輸入介面取值，禁止暗中讀取另一份模型的最新版本。
- **BR-05　發布。** 採整份模型快照。先編輯定義、驗證與編譯，再登錄核心規則版本及綁定。artifact_ref 存編譯成品摘要，關聯資料是規則原始定義。封存後複製成新版修改。PR #29 的來源及重播設計可另接，不是本稿建表先決條件。

<a id="erd"></a>
## 3　規則定義關聯圖

實線表示父鍵參與子表主鍵，虛線為其他參照。節點的四種子型須互斥且完備。圖上零或一表示各單獨子型的基數。UK1 兩欄合計唯一。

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

### 相依檢查

依 BR-01 至 BR-05，假設同一資料來源代碼的型別由該版介面宣告，允許不同節點採用不同投影。以下每個候選鍵決定全列，主屬性為所有候選鍵的聯集。各值為單一原子，無多值欄。以完整鍵決定其餘欄位的相依集合檢查，沒有部分相依或非鍵傳遞相依。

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

若把 hit_policy 複製到每一條決策列，會只依賴模型與表名，形成部分相依。因此由決策表保存，兩者交集是決策表完整鍵，能無損接回有規則列的資料。若企業資料目錄已強制每個 source_code 全域只有一種型別，應移除 input_nodes.value_type 並改從目錄取得。

<a id="sql"></a>
## 5　PostgreSQL 16 完整定義及範例資料

搭配 v0.1.6 通用或壽險精簡版任一核心。僅依賴既有 product.benefit_types 和 product.benefit_rules。下列第一段建立定義表。第二段是可讀回的完整範例模型，假設已存在 INPATIENT 給付類別，實際建置須用商品目錄中的代碼。第三段示範綁定，目標核心規則版本須已建妥。

```sql
create schema rules;

create table rules.model_versions (
  model_id uuid not null,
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
  check (value_type in ('NUMBER','MONEY','DATE','BOOLEAN','CODE','DATE_SET'))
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
```

### 寫入規則內容

本例為可重複讀取的單一模型版本。重複插入相同版本應被鍵擋下。

```sql
insert into rules.model_versions (model_id, model_code, version_code, language_version) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'OUTPATIENT', '1', 'CORE-1');

insert into rules.nodes (model_id, node_code) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'cost'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'other'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'prior'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'day'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'days'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'plan'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'zero'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'max_count'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'plan1'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'plan2'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'd1'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'd2'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'cap'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'always'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'duplicate'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'exhausted'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'ok'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'p1'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'p2'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'deductible'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'already'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'full'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'reason'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'offset'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'net'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'limit'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'bounded'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'positive'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'allowed'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'amount');

insert into rules.input_nodes (model_id, node_code, source_code, value_type) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'cost', 'ELIGIBLE_COST', 'MONEY'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'other', 'OTHER_ORIGINAL_RECEIPT_PAID', 'MONEY'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'prior', 'PRIOR_ANNUAL_COUNT', 'NUMBER'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'day', 'PROCEDURE_DAY', 'DATE'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'days', 'PAID_PROCEDURE_DAYS', 'DATE_SET'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'plan', 'PLAN_CODE', 'CODE');

insert into rules.benefit_inputs (model_id, node_code, benefit_code, provision_ref) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'days', 'INPATIENT', '8.3.8'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'days', 'INPATIENT', '8.3.9');

insert into rules.constants (model_id, node_code, value_type, literal_value) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'zero', 'MONEY', '0'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'max_count', 'NUMBER', '6'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'plan1', 'CODE', 'P1'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'plan2', 'CODE', 'P2'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'd1', 'MONEY', '15000'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'd2', 'MONEY', '20000'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'cap', 'MONEY', '25000'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'always', 'BOOLEAN', 'true'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'duplicate', 'CODE', 'COVERED_ELSEWHERE'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'exhausted', 'CODE', 'COUNT_LIMIT'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'ok', 'CODE', 'PROCEED');

insert into rules.operations (model_id, node_code, operator_code) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'p1', 'EQ'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'p2', 'EQ'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'already', 'CONTAINS'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'full', 'GE'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'offset', 'MAX'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'net', 'SUB'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'limit', 'SUB'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'bounded', 'MIN'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'positive', 'MAX'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'allowed', 'EQ');

insert into rules.arguments (model_id, node_code, position_no, operand_code) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'p1', 1, 'plan'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'p1', 2, 'plan1'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'p2', 1, 'plan'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'p2', 2, 'plan2'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'already', 1, 'days'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'already', 2, 'day'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'full', 1, 'prior'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'full', 2, 'max_count'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'offset', 1, 'deductible'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'offset', 2, 'other'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'net', 1, 'cost'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'net', 2, 'offset'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'limit', 1, 'cap'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'limit', 2, 'deductible'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'bounded', 1, 'net'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'bounded', 2, 'limit'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'positive', 1, 'zero'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'positive', 2, 'bounded'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'allowed', 1, 'reason'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'allowed', 2, 'ok');

insert into rules.decision_tables (model_id, node_code, hit_policy) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'deductible', 'UNIQUE'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'reason', 'FIRST'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'amount', 'FIRST');

insert into rules.decision_rows (model_id, node_code, row_no, condition_code, result_code) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'deductible', 10, 'p1', 'd1'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'deductible', 20, 'p2', 'd2'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'reason', 10, 'already', 'duplicate'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'reason', 20, 'full', 'exhausted'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'reason', 30, 'always', 'ok'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'amount', 10, 'allowed', 'positive'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'amount', 20, 'always', 'zero');

insert into rules.outputs (model_id, output_code, node_code) values
  ('2371bd80-566d-4aac-8591-161c978d8792', 'PAYABLE', 'amount'),
  ('2371bd80-566d-4aac-8591-161c978d8792', 'ROUTING_REASON', 'reason');
```

### 將商品給付綁定至已驗證的模型

以 PostgreSQL 預備語句示範，$1 為目標給付規則版本 UUID，先由商品服務核對商品及條款，實際執行另由該服務處理。

```sql
prepare bind_model(uuid) as
insert into rules.bindings (rule_version_id,model_id)
values ($1,'2371bd80-566d-4aac-8591-161c978d8792');
```

## 6　如何讀回及執行

1. 由商品、條款版、適用日與給付選出核心規則版。讀 bindings 取得 model_id，從 outputs 找到要求的輸出節點。
2. 先驗全圖。每節點必有且只有一種子型，所有參照須同版，所有引數從 1 連續排序，不能有自我引用或多層循環。驗證包括未命中的分支與未公開節點。編譯器應拒絕未定義的函數、空決策、混合結果型別與無法解析的來源。跨給付依賴也須檢查環。
3. CORE-1 範例採十進位。NUMBER 用十進位字串，MONEY 必須同幣，DATE 採 ISO 日期，BOOLEAN 僅允許 true、false，CODE 為單一代碼。日期集合由提供者依適用範圍組出，不將清單寫進常數。EQ 要求同型，GE 比較同單位，SUB、MIN、MAX 取兩個同單位值，CONTAINS 取日期集合及日期。禁止直接執行常數內容。
4. PAID_PROCEDURE_DAYS 由已確認給付的手術事實投影日期，按 benefit_inputs 取指定來源款次聯集，限同標的及適用事故。已查無傳空集合，未知須補件。PRIOR_ANNUAL_COUNT 排除本次及被取代的重算版本。OTHER_ORIGINAL_RECEIPT_PAID 只計合格的其他正本實支。這些資料介面的業務查詢另由領域服務實作。
5. FIRST 依 row_no 遞增求值，首筆成立即停止。UNIQUE 必須恰一筆成立。沒有命中、命中衝突或必要資料未知時停止自動決定。只計算被選結果，重複引用可在單次呼叫內共用值。商品版本須在發布前驗計劃適用性，即使該次未進入扣抵分支。
6. 發布交易應驗模型完整性、適用條款、輸入介面與編譯摘要，鎖定綁定及子表。這些跨表條件、不可變控制及引擎實作不由本節主外鍵保證。新增條款可透過新節點、規則列和常數表示。新增語言能力仍要擴充執行器。

<a id="test"></a>
## 7　從範例 INSERT 讀回的靜態試算

以 Python、pglast 讀取本文第二段 SQL 的實際資料列，依引數及決策順序求值。以同一個解譯器測試，將計劃 1 自負額在記憶體副本改成 16,000，試算結果由 5,000 變成 4,000。範例介面已提供篩選後的日期集合。此測試沒有啟動資料庫，也未驗證外部資料提供者或完整商品。

|條件變化|預期結果|
|---|---|
|基準、同日前已給付、前一日給付|5,000、0、5,000|
|同日且已六次、只有已六次|0，理由分別為重複給付、超次數|
|費用 30,000、他保 18,000、計劃 2 費用 30,000、費用 10,000|10,000、2,000、5,000、0|
|無法確認既往給付、未知計劃且進入扣抵分支|均停止試算|
|只更改自負額參數|4,000|

<details>
<summary>展開範例解譯器與十二組測試</summary>

```python
from pathlib import Path
from pglast import parse_sql
from decimal import Decimal
from datetime import date
from operator import sub,eq,ge,contains
import re
doc=Path('claims_rule_definitions.md').read_text()
sql=re.findall(r'\x60\x60\x60sql\n([\s\S]*?)\x60\x60\x60',doc)
data={}
for q in parse_sql(sql[1]):
    ins=q.stmt
    data[ins.relation.relname]=[[getattr(x.val,'sval',None) if hasattr(x.val,'sval') else x.val.ival for x in row] for row in ins.selectStmt.valuesLists]
def index(name):
    return {r[1]:r[2:] for r in data[name]}
inputs,constants,ops,tables,outputs=map(index,['input_nodes','constants','operations','decision_tables','outputs'])
classes=[inputs,constants,ops,tables]
assert set(index('nodes'))==set().union(*classes)
assert sum(map(len,classes))==len(index('nodes'))
def children(name,n):
    return sorted(r[2:] for r in data[name] if r[1]==n)
def calc(context):
    def val(n,stack=()):
        if n in stack: raise ValueError('cycle')
        def get(x): return val(x,stack+(n,))
        if n in inputs:
            code,typ=inputs[n]
            if context.get(code) is None: raise ValueError('missing '+code)
            return context[code]
        if n in constants:
            typ,x=constants[n]
            if typ in ('NUMBER','MONEY'): return Decimal(x)
            if typ=='BOOLEAN':return {'true':True,'false':False}[x]
            return x
        if n in ops:
            f={'SUB':sub,'MAX':max,'MIN':min,'GE':ge,'EQ':eq,'CONTAINS':contains}[ops[n][0]]
            return f(*(get(k) for _,k in children('arguments',n)))
        hits=[]
        for _,cond,result in children('decision_rows',n):
            if get(cond):
                hits.append(result)
                if tables[n][0]=='FIRST':break
        if len(hits)!=1: raise ValueError('no unique hit')
        return get(hits[0])
    return val(outputs['PAYABLE'][0]),val(outputs['ROUTING_REASON'][0])
day=date(2026,1,10)
base=dict(ELIGIBLE_COST=20000,OTHER_ORIGINAL_RECEIPT_PAID=0,PRIOR_ANNUAL_COUNT=5,
          PROCEDURE_DAY=day,PAID_PROCEDURE_DAYS=set(),PLAN_CODE='P1')
cases=[({},(5000,'PROCEED')),({'PAID_PROCEDURE_DAYS':{day}},(0,'COVERED_ELSEWHERE')),
       ({'PAID_PROCEDURE_DAYS':{day},'PRIOR_ANNUAL_COUNT':6},(0,'COVERED_ELSEWHERE')),
       ({'PRIOR_ANNUAL_COUNT':6},(0,'COUNT_LIMIT')),
       ({'ELIGIBLE_COST':30000},(10000,'PROCEED')),
       ({'OTHER_ORIGINAL_RECEIPT_PAID':18000},(2000,'PROCEED')),
       ({'PLAN_CODE':'P2','ELIGIBLE_COST':30000},(5000,'PROCEED')),
       ({'ELIGIBLE_COST':10000},(0,'PROCEED')),
       ({'PAID_PROCEDURE_DAYS':{date(2026,1,9)}},(5000,'PROCEED'))]
for delta,expected in cases:assert calc(base|delta)==expected
for d in [{'PAID_PROCEDURE_DAYS':None},{'PLAN_CODE':'P3'}]:
    try:calc(base|d)
    except ValueError:pass
    else:raise AssertionError('expected manual review')
constants['d1'][1]='16000'
assert calc(base)==(4000,'PROCEED')
print('12 checks passed')

```

</details>
