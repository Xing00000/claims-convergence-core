# 理賠規則引擎 ERD 與資料字典｜v0.1.9 條款反驗修正版

**適用範圍**　這是兩版核心共用的規則來源與重播擴充設計。搭配 v0.1.9 的 [通用版](./insurance_claims_v0_1_9.md)及[壽險精簡版](./life_claims_simple_v0_1_9.md)。規則內容由[規則定義](./claims_rule_definitions.md)管理。文中固定行號連結指向 PR #28 的歷史基線。以下含本次擴充的完整 DDL，須搭配一份基線。本文未部署資料庫或發布規則。

**識別鍵**　`receipt_version_id` 由 PostgreSQL 18 預設 `uuidv7()`。服務預配或匯入時傳原值，版本依業務欄位判斷。

**BR-84 計算責任**　規則引擎輸出金額、上限與採用版本。分配、準備金、請款各由權責服務計算並獨立保存原始輸入、結果和演算法版本。資料庫核對關聯、版本、金額守恆與授權。詳見[服務計算契約](./claims_rule_definitions.md#service84)。

**BR-83 核對**　實支按申請項目及分攤鍵採用，原幣控額後逐行轉案件幣。受領停領不改變給付權利。壽險版須按判準指定查驗時點。詳見[逐案靜態反證](acceptance/claims.feature)。

**通用費用（BR-82）**　[通用版](./insurance_claims_v0_1_9.md#expense82)與[壽險版](./life_claims_simple_v0_1_9.md#expense82)共用憑證、費用行及分攤序號。規則輸入 `self_paid` 表示依證據核實的自付額，不可直接代入原列金額 `line_amount`。需要逐筆就醫的規則在核心 `rule_fact_inputs` 指定 `expense_encounters` 且 `allow_absence=false`。重播使用封存的版本與分攤鍵。

**受領指定（BR-81）**　規則引擎保留給付認定及理算依據。分配封存後，由理賠端另行核定實際收款人。代領人更換沿用原核賠與分配，依受領明細鍵追查原付款。詳見[通用版](./insurance_claims_v0_1_9.md#recipients)及[壽險版](./life_claims_simple_v0_1_9.md#recipients)。

[設計範圍](#design) · [條款反驗](#cases) · [關聯圖](#diagrams) · [逐欄字典](#dictionary) · [正規化](#normal) · [封存與追查](#review) · [擴充 DDL](#ddl) · [驗證](#checks)

**BR-85**　完整建置依序套用核心、本擴充及規則定義。商品規則從發布起禁止追加協調條件、覆核要求、條款修飾及輸入宣告。詳見 [領域與驗算契約](README.md)。

**核心修訂 BR-75、79、80**　給付規則發布前須建立核心的 `product.award_requirements`，純計息規則不要求給付約束。核心與擴充需同時更新。一般發布以資料庫時鐘為準，受控移轉依核心的 `claim.record_time79` 保留原始登錄時刻。不存在的批次使用明確的業務錯誤。

<a id="design"></a>
## 1　設計範圍與決策

**核給整筆、核給了什麼、實際收到什麼，分別建模。** 住院給付都為 10,000 元時，只有明確涵蓋該日手術的案件才觸發門診手術重複給付限制。核給失能金 30 時，先後受領 10、20 分別留證。核給金額沒有改變也能觸發重審。

|資料來源|最小可回查單位|更正切入點|
|---|---|---|
|決定總額、資格|整筆封存決定|原決定及給付間的對應關係|
|同日、同項已核給|決定、涵蓋行、款次和事實版本|原涵蓋行及後繼決定，金額相同仍重審|
|實際受領、外部先賠|受領分項版本，內部受領另指向付款分配行|受領歷程的新舊對象和事故|
|他保、占額、保額|投保項目版本、占額事件、過帳或保額異動|既有採用行及查詢範圍，包含原先查無的情況|
|延滯利息|分配、期限、計息規則版、已知時點和金流清單|晚到付款、退匯及沖回，按分配行回查|

**這次新增 20 張關係表。** 規則發布與綁定 3 張，核給涵蓋 1 張，他保歷程 1 張，實際受領 3 張，查核範圍 1 張，具體來源關聯 8 張，利息封存 3 張。另有 3 個既有表各補一個登錄時間欄。8 張來源關聯分別指向真實父鍵，避免用文字識別碼代替外鍵。公式、比例、等待期、合併期間、退匯歸責及取整保留在不可變規則包。

|規則|性質|決定及界線|
|---|---|---|
|BR-01|設計假設|一版一次發布、至多一次撤回，再發布須用新鍵。規則原件可重用，原版與核准依據可取回。|
|BR-02|已確認及設計假設|一次理算有一個頂層規則版本。每角色一種來源、一種值域，可查多筆。用不同角色表示相異用途。自動跨給付採用預設限同保單及同標的。跨公司投保由他保資料處理。|
|BR-03|已確認|決定可涵蓋多個費用或處置，允許一筆決定有多個款次。覆核後才確定範圍，封存後只准新決定更正。|
|BR-04|設計假設|同一他保投保項目的原件逐版追加。每版獨立記保額、保障類別及對象，允許當事人或分類更正。|
|BR-05|設計假設|一次受領可拆成多個具來源識別的分項。來源性質得經查證更正，每分項版本只有一對付款與受領當事人、一事故、一幣別。內部受領分項各歸一付款分配行，外部先賠須有獨立證明。|
|BR-06|已確認|一次理算同一角色可查多個範圍。同範圍可以零候選，有憑據才表示查過。未知或待補件不得當成已查無。|
|BR-07|設計假設|同一版本來源在一個角色的不同範圍可被多次檢查，最多採用一次。採用資料可共同構成一個輸入，後續步驟可重用輸入。|
|BR-08|已確認及設計假設|計息依給付、完整性、期限及分配，各自封存。付款或退回業務日與登錄時刻不同。已封存案件依原得知截止點重播。|

待商品主管判定的事項包括「所支付」所指的核給或實付時點、互斥項目未指定選擇權時的決定方式，以及退匯歸責。沒有明文或授權時轉人工判斷。

### 既有資料的責任

|流程|沿用的表與用途|應調整處|
|---|---|---|
|條款與適用|clause_versions、coverage_clauses、coverage_terms、benefit_rules、rule_modifiers|條款版、投保項次效期、規則版各自獨立。相同公式可共用原件摘要，避免因此誤共用商品適用範圍。|
|規則身分|[calculation_rule_versions](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L13786-L13813) 以 UUID 或 (rule_code, version_code) 唯一識別，已有生效區間和 artifact_ref|保留既有版本表。規則代碼是穩定名稱，除非另有規則層屬性，不另建空殼主檔。|
|事實與判準|rule_fact_inputs、run_fact_checks、run_fact_changes、benefit_criteria、criterion_outcomes、run_assessments|保留具型別的事實版本，事實和條款認定分離。全域 criterion_outcomes 只能做碼表，不能把「碼存在」當成該版本可判此結果。|
|一次執行|claim_calculations、run_basis_dates、run_clauses、run_coverage_terms、run_evidence|沿用 run_id，避免另建一張成功執行表。失敗重試放服務操作紀錄，若失敗本身有法定留存要求再建業務實體。|
|運算跡證|calculation_inputs、calculation_steps、step_operands、calculation_segments、calculation_items|輸入與步驟是本次執行記錄。公式定義仍在規則包。正式引用使用外鍵，禁止把來源 UUID 塞進 code_value。|
|建議與人核|[rule_conclusions、decision_exceptions](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15326-L15346)、run_reviews、claim_decisions、decision_seals|規則結論、例外授權及人員決定分開保存。必須補件、待人工判斷時，不可偽造 DENIED。建議沿用審查事項、文件及完整性流程，待條件具備再產生最終建議。|
|封存與重播|[run_archives](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L20931-L20944)、replay_attempts|核對引擎、規則、輸入、輸出四個摘要，外部原件缺失須回報無法重播。原案重播與更正後重新理算分開。|
<a id="cases"></a>
## 2　七份條款，十六組修正驗收

以下引用 [Arcpoise 固定版本](https://github.com/Xing00000/Arcpoise/tree/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources) 正規化文本。三份富邦人壽商品條款、旅行業責任保險參考條款、商業火災保險基本條款與兩份附加條款。第 02–04、08、15、16 案驗通用版。數字為同幣別測試案例，其他資格假設成立。未複核原始 PDF 或個案批註。

|案號及條文|輸入與預期結果|修正後應如何留證或追查|
|---|---|---|
|01　[綜合住院 §12](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L158) [2](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L280-L290) [3](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L306-L308)|82% 改為 58%，5,000 手術限額衍生的 30% 療養金從 1,230 改為 870。|若按核給額，DECISION 連到 D1 與新 D2。若須付訖，另驗 RECEIPT，不能逕用核准額。|
|02　[旅行業責任 §5](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L38-L47)|死亡金 100，失能核給 30。受領 0、10、30 分別應付 100、90、70。第二筆撤銷回到 90，舊案仍為 70。|兩筆受領各一鍵。舊版明細和查詢範圍均可反查，無須改失能決定。|
|03　[旅行業責任 §5](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L44-L46)|合併失能額 70 減前失能 40，低於單獨 40 故取 40。80 減 30 則取 50。|FACT 與認定角色保存先前失能，擬制額為計算步驟。不得虛建付款。跨案件取證後於本案按判準認定。|
|04　[旅行業責任 §18](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L128-L130)|限額 100，業者先賠 30。通常請求權人及業者上限為 70、30，另有不得扣除約定則為 100、0。|ADVANCE 加約定憑據。理算只定責任，權利分配另驗受款人，付款另行執行。|
|05　[憶心相守 §16](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L225-L238)|符合喪葬限額條件。模擬限額 100，先順位占 20，A 保額 60，補登同順位 B 保額 40，A 從 60 變 48，B 為 32。更正 B 較晚後為 60、20。|OTHER 查對象與保障類別。即使 B 未受償，也從新舊範圍命中 A。要保時間未明須按條款判斷同順位。|
|06　[綜合住院 §13–14](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L166-L180) [2](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L295-L298)|日額 130，31 日得 4,160。符合增值為 4,992。恰滿 24 個月或補到 8 個月前另一事故且無其他適用事由則為 4,160。|FACT 依當事人、連續效期及查詢窗追舊就醫，即使尚未求償。保留重新起算與日額選擇依據。|
|07　[全鑫 §12](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L220-L227) [2](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L389-L402)|年限額 750,000，已付 730,000，未申請但應付 10,000，餘 10,000。過帳後仍餘 10,000，權利撤銷則餘 20,000。|HOLD 與 POSTING 分列。兩筆各 5,000 不得共同沖掉只有 5,000 的過帳。|
|08　[商火基本 §31](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E5%9F%BA%E6%9C%AC%E6%A2%9D%E6%AC%BE.txt#L257-L265)|100 先賠 40，第二次損失 80。復額 40 在事故前生效可賠 80，在事故後生效仍為 60。|AMOUNT 固定異動和保額種類。晚登錄也能追舊案。|
|09　[綜合住院 §11](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L110-L115)|收齊文件後 15 日期限及可歸責條件分別認定。K2 才得知發生日早於 K1 的退匯。|K1 的計息原件保持不變。K2 只把相關分配交付重審，另核對本金區段及停息事由。|
|10　[全鑫 §8、§9](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L137-L147) [2](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L171-L183) [3](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L156) [4](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L389-L399)|兩案住院都付 10,000。當日手術合格實支 20,000，自負額 15,000，限額 25,000。已依指定款次給付 X 時為 0，僅涵蓋另一日 Y 時為 5,000。|COVERED 連到具體事實及款次。依約另查實付。新決定更改 X、Y 涵蓋範圍，兩日的可能給付均重審。|
|11　[憶心相守 §14–15](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L49-L64) [2](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L205-L223)|保額百萬，第二年符合輕度為 5 萬。中重度持續 90 日屆滿仍生存且第 2 年後，繳費期內 100 萬，屆滿後 105 萬。|診斷與認定分開，基準日、資格區間、保額及契約效力各自存證，不預設扣輕度金。|
|12　[綜合住院、全鑫](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L38-L39) [2](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L215-L219)|同病出院第 10 天換院，綜合住院合併，全鑫要求同院。|同一事實可對應兩個條款群組，查核各自指到當次採用群組。|
|13　[全鑫 §9–10](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L181-L183) [2](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L213-L214)|同場同部位只賠一項。已有 5 次可審第 6 次，已有 6 次不能再給。|部位及場次走 FACT。互斥由規則判斷，有選擇權才記選擇。次數沿用額度帳戶。|
|14　[全鑫 §7](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L94-L101) [2](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L389-L392) [3](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L220-L225)|合格房費 2,800，自負額 1,000，他保正本已賠 1,600，限額 3,000。取大扣抵得 1,200，他保不列入則 1,800。|他保實支沿用付款與收據行。未付投保資料不能充作付款。|
|15　[商火地震 §2](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%9C%B0%E9%9C%87%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L8-L16)|損失 60 與 40，比例 80%，自負額 10，相隔 71 小時合併為 70，73 小時分開為 60。|依條款分組後先乘比例再扣自負額，重建受改變的兩組成員。|
|16　[商火租金 §5–7](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E7%A7%9F%E9%87%91%E6%90%8D%E5%A4%B1%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE(%E5%95%86%E6%A5%AD%E9%81%A9%E7%94%A8).txt#L28-L43)|已處理期間限制的租損 85，復原費 30，減損 20，費用至多 20，合計因限額收斂為 100。|分存兩項證明、計算步驟及共用額度。不得擅定兩項分攤順位。|

<a id="diagrams"></a>
## 3　依業務流程排列的關聯圖

圖中實線代表父鍵參與子表主鍵，虛線代表其他外鍵。圈表示可無，分岔表示可多筆。每圖只展開本組新增表。既有表與其他圖的父表顯示中英名稱。UK1 標記組合唯一鍵成員。圖上每條關聯均有對應外鍵，跨表檢核另見第 6 節。


### 圖 1　規則發布及給付依賴

同一給付可接不同來源，輸入角色由規則版定義。

```mermaid
erDiagram
  direction TB
  rule_release_events["rule_release_events　規則發布事件"] {
    uuid rule_version_id PK,FK "UK1"
    text event_kind PK
    timestamptz recorded_at  "UK1"
    text actor_ref
    uuid evidence_id FK
  }
  rule_benefit_inputs["rule_benefit_inputs　規則輸入角色"] {
    uuid rule_version_id PK,FK
    text input_code PK
    text source_kind
    text value_kind
    boolean allow_empty
  }
  benefit_input_bindings["benefit_input_bindings　契約給付輸入對應"] {
    uuid coverage_id PK,FK
    text benefit_ref PK,FK
    uuid rule_version_id PK,FK
    text input_code PK,FK
    uuid source_coverage_id PK,FK
    text source_benefit_ref PK,FK
  }
  calculation_rule_versions["calculation_rule_versions　理算規則版本"]
  evidence_records["evidence_records　來源憑據"]
  benefit_rules["benefit_rules　給付規則"]
  coverage_benefits["coverage_benefits　投保給付項目"]
  calculation_rule_versions ||--o{ rule_release_events : "規則版本"
  evidence_records ||..o{ rule_release_events : "憑據版本"
  benefit_rules ||--o{ rule_benefit_inputs : "給付規則"
  coverage_benefits ||--o{ benefit_input_bindings : "目標給付"
  rule_benefit_inputs ||--o{ benefit_input_bindings : "輸入角色"
  coverage_benefits ||--o{ benefit_input_bindings : "來源給付"
```

### 圖 2　核給範圍與他保投保版本

兩條獨立路徑分開記錄本公司實際核給與他保承保情形。

```mermaid
erDiagram
  direction TB
  decision_covered_items["decision_covered_items　核賠涵蓋明細"] {
    uuid decision_id PK,FK "UK1"
    integer covered_no PK
    uuid clause_version_id FK "UK1"
    text provision_ref  "UK1"
    uuid change_id FK "UK1"
  }
  other_coverage_versions["other_coverage_versions　他保投保項目版本"] {
    uuid other_id PK,FK
    text series_ref  "UK1"
    integer version_no  "UK1"
    text benefit_code FK
    boolean is_void
  }
  claim_decisions["claim_decisions　核賠決定"]
  clause_versions["clause_versions　條款版本"]
  fact_changes["fact_changes　事實更正"]
  other_insurance_coverages["other_insurance_coverages　他保投保資料"]
  benefit_types["benefit_types　給付類別"]
  claim_decisions ||--o{ decision_covered_items : "核定歸屬"
  clause_versions ||..o{ decision_covered_items : "實際條款版"
  fact_changes ||..o{ decision_covered_items : "涵蓋的事實版本"
  other_insurance_coverages ||--o| other_coverage_versions : "投保原件"
  benefit_types ||..o{ other_coverage_versions : "保障類別"
```

### 圖 3　實際受領與先賠

一份證據可以支援多筆受領，受領分項可以來自同一個付款行。

```mermaid
erDiagram
  direction TB
  receipt_versions["receipt_versions　實際受領版本"] {
    uuid receipt_version_id PK
    text transfer_ref  "UK1"
    text receipt_kind
    timestamptz recorded_at  "UK1"
    uuid incident_id FK
    uuid payer_id FK
    uuid recipient_id FK
    timestamptz received_at
    numeric amount
    text currency_code
    boolean is_void
  }
  receipt_payout_lines["receipt_payout_lines　受領對應付款行"] {
    uuid receipt_version_id PK,FK
    text payment_ref FK
    uuid allocation_id FK
  }
  receipt_evidence["receipt_evidence　受領憑據"] {
    uuid receipt_version_id PK,FK
    uuid evidence_id PK,FK
  }
  incidents["incidents　事故"]
  parties["parties　當事人"]
  payout_lines["payout_lines　付款分配行"]
  evidence_records["evidence_records　來源憑據"]
  incidents ||..o{ receipt_versions : "相關事故"
  parties ||..o{ receipt_versions : "實際付款方"
  parties ||..o{ receipt_versions : "實際受領方"
  receipt_versions ||--o| receipt_payout_lines : "受領版本"
  payout_lines ||..o{ receipt_payout_lines : "原付款分配行"
  receipt_versions ||--o{ receipt_evidence : "受領版本"
  evidence_records ||--o{ receipt_evidence : "憑據版本"
```

### 圖 4　查核範圍

各範圍保留依據。查無資料仍有範圍列。

```mermaid
erDiagram
  direction TB
  run_check_scopes["run_check_scopes　理算查核範圍"] {
    uuid run_id PK,FK
    text input_code PK
    integer scope_no PK
    uuid evidence_id FK
    uuid party_id FK
    text benefit_code FK
    uuid event_group_id FK
    uuid coverage_term_id FK
    text amount_type FK
    text account_ref FK
    timestamptz from_at
    timestamptz until_at
  }
  claim_calculations["claim_calculations　理算"]
  run_evidence["run_evidence　理算憑據"]
  parties["parties　當事人"]
  benefit_types["benefit_types　給付類別"]
  run_event_groups["run_event_groups　理算採用事故群組"]
  coverage_amounts["coverage_amounts　承保金額"]
  limit_accounts["limit_accounts　額度帳戶"]
  claim_calculations ||--o{ run_check_scopes : "本次理算"
  run_evidence ||..o{ run_check_scopes : "同次查核佐證"
  parties |o..o{ run_check_scopes : "查詢對象"
  benefit_types |o..o{ run_check_scopes : "查詢給付類別"
  run_event_groups |o..o{ run_check_scopes : "本次事故群組"
  coverage_amounts |o..o{ run_check_scopes : "保額範圍"
  limit_accounts |o..o{ run_check_scopes : "額度帳戶"
```

### 圖 5　整體決定與涵蓋行

整筆金額與某一手術是否已獲給付可以獨立查核。

```mermaid
erDiagram
  direction TB
  run_benefit_sources["run_benefit_sources　決定查核明細"] {
    uuid run_id PK,FK
    text input_code PK,FK
    integer scope_no PK,FK
    uuid source_decision_id PK,FK
    integer item_no FK
    text excluded_reason
  }
  run_covered_items["run_covered_items　核給範圍查核明細"] {
    uuid run_id PK,FK
    text input_code PK,FK
    integer scope_no PK,FK
    uuid source_decision_id PK,FK
    integer covered_no PK,FK
    integer item_no FK
    text excluded_reason
  }
  run_check_scopes["run_check_scopes　理算查核範圍"]
  calculation_inputs["calculation_inputs　運算輸入"]
  decision_seals["decision_seals　決定封存"]
  decision_covered_items["decision_covered_items　核賠涵蓋明細"]
  run_check_scopes ||--o{ run_benefit_sources : "查詢範圍"
  calculation_inputs |o..o{ run_benefit_sources : "採用的運算行"
  decision_seals ||--o{ run_benefit_sources : "已封存決定"
  run_check_scopes ||--o{ run_covered_items : "查詢範圍"
  calculation_inputs |o..o{ run_covered_items : "採用的運算行"
  decision_seals ||--o{ run_covered_items : "已封存決定"
  decision_covered_items ||--o{ run_covered_items : "核給明細"
```

### 圖 6　實際受領與他保

可以選用多筆受領，也能判定另有承保而尚未付款。

```mermaid
erDiagram
  direction TB
  run_received_amounts["run_received_amounts　受領或先賠查核明細"] {
    uuid run_id PK,FK
    text input_code PK,FK
    integer scope_no PK,FK
    uuid receipt_version_id PK,FK
    integer item_no FK
    text excluded_reason
  }
  run_other_coverages["run_other_coverages　他保投保查核明細"] {
    uuid run_id PK,FK
    text input_code PK,FK
    integer scope_no PK,FK
    uuid other_id PK,FK
    integer item_no FK
    text excluded_reason
  }
  run_check_scopes["run_check_scopes　理算查核範圍"]
  calculation_inputs["calculation_inputs　運算輸入"]
  receipt_versions["receipt_versions　實際受領版本"]
  other_coverage_versions["other_coverage_versions　他保投保項目版本"]
  run_check_scopes ||--o{ run_received_amounts : "查詢範圍"
  calculation_inputs |o..o{ run_received_amounts : "採用的運算行"
  receipt_versions ||--o{ run_received_amounts : "受領版本"
  run_check_scopes ||--o{ run_other_coverages : "查詢範圍"
  calculation_inputs |o..o{ run_other_coverages : "採用的運算行"
  other_coverage_versions ||--o{ run_other_coverages : "他保投保版本"
```

### 圖 7　保額及事實

保額異動和事實更正沿用各自的歷史鍵。

```mermaid
erDiagram
  direction TB
  run_amount_movements["run_amount_movements　保額異動查核明細"] {
    uuid run_id PK,FK
    text input_code PK,FK
    integer scope_no PK,FK
    uuid movement_id PK,FK
    integer item_no FK
    text excluded_reason
  }
  run_scope_facts["run_scope_facts　查核範圍事實明細"] {
    uuid run_id PK,FK
    text input_code PK,FK
    integer scope_no PK,FK
    uuid change_id PK,FK
    integer item_no FK
    text excluded_reason
  }
  run_check_scopes["run_check_scopes　理算查核範圍"]
  calculation_inputs["calculation_inputs　運算輸入"]
  coverage_amount_movements["coverage_amount_movements　保額異動"]
  fact_changes["fact_changes　事實更正"]
  run_check_scopes ||--o{ run_amount_movements : "查詢範圍"
  calculation_inputs |o..o{ run_amount_movements : "採用的運算行"
  coverage_amount_movements ||--o{ run_amount_movements : "保額異動"
  run_check_scopes ||--o{ run_scope_facts : "查詢範圍"
  calculation_inputs |o..o{ run_scope_facts : "採用的運算行"
  fact_changes ||--o{ run_scope_facts : "事實版本"
```

### 圖 8　占額與正式過帳

保留未申請權利與入帳後的兩套依據，避免重複計入。

```mermaid
erDiagram
  direction TB
  run_hold_inputs["run_hold_inputs　占額查核明細"] {
    uuid run_id PK,FK
    text input_code PK,FK
    integer scope_no PK,FK
    uuid hold_id PK,FK
    timestamptz recorded_at PK,FK
    integer item_no FK
    text excluded_reason
  }
  run_posting_inputs["run_posting_inputs　額度過帳查核明細"] {
    uuid run_id PK,FK
    text input_code PK,FK
    integer scope_no PK,FK
    uuid decision_id PK,FK
    text account_ref PK,FK
    integer item_no FK
    text excluded_reason
  }
  run_check_scopes["run_check_scopes　理算查核範圍"]
  calculation_inputs["calculation_inputs　運算輸入"]
  limit_hold_events["limit_hold_events　占額事件"]
  limit_movements["limit_movements　額度過帳"]
  run_check_scopes ||--o{ run_hold_inputs : "查詢範圍"
  calculation_inputs |o..o{ run_hold_inputs : "採用的運算行"
  limit_hold_events ||--o{ run_hold_inputs : "占額歷程"
  run_check_scopes ||--o{ run_posting_inputs : "查詢範圍"
  calculation_inputs |o..o{ run_posting_inputs : "採用的運算行"
  limit_movements ||--o{ run_posting_inputs : "額度過帳"
```

### 圖 9　分配後的計息

利息理算獨立封存，再沿分配定位原始金流。

```mermaid
erDiagram
  direction TB
  interest_archives["interest_archives　利息理算封存"] {
    uuid calculation_id PK,FK
    uuid rule_version_id FK
    timestamptz knowledge_at
    text engine_hash
    text input_hash
    text output_hash
  }
  interest_payment_sources["interest_payment_sources　計息採用付款"] {
    uuid calculation_id PK,FK
    text payment_ref PK,FK
  }
  interest_return_sources["interest_return_sources　計息採用退匯"] {
    uuid calculation_id PK,FK
    uuid return_id PK,FK
  }
  late_interest_calculations["late_interest_calculations　延滯利息理算"]
  calculation_rule_versions["calculation_rule_versions　理算規則版本"]
  payouts["payouts　付款"]
  payment_returns["payment_returns　逐次退匯"]
  late_interest_calculations ||--o| interest_archives : "利息理算"
  calculation_rule_versions ||..o{ interest_archives : "利息規則版本"
  interest_archives ||--o{ interest_payment_sources : "計息截止點"
  payouts ||--o{ interest_payment_sources : "付款"
  interest_archives ||--o{ interest_return_sources : "計息截止點"
  payment_returns ||--o{ interest_return_sources : "逐次退匯"
```

<a id="dictionary"></a>
## 4　逐表及逐欄字典

欄位的「必要」表示資料是否必填。條件欄在對應情境才填。PK 是主鍵，UK 是其他候選鍵，FK 編號只在各表內有效。每表下方列出完整群組及外鍵順序。所有外鍵限制刪除。列序按業務採用順序，建表順序另依相依關係排列。


### 4.1　`product.rule_release_events`　規則發布事件

一列代表某規則版本的一次發布或撤回。依據 BR-01。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`rule_version_id`|uuid|是|PK、UK1、FK1|辨識不可變的規則包版本|
|`event_kind`|text|是|PK|區分發布及撤回，禁止同版重複發布|
|`recorded_at`|timestamptz|是|UK1|還原當時可選版本，沿用系統登錄時間|
|`actor_ref`|text|是|—|指明發布或撤回的責任人|
|`evidence_id`|uuid|是|FK2|定位核准文件或包含多份簽核的封存清單|

- PK `(rule_version_id, event_kind)`，UK1 `(rule_version_id, recorded_at)`
- FK1 `(rule_version_id)` → `product.calculation_rule_versions(rule_version_id)`（規則版本）
- FK2 `(evidence_id)` → `evidence.evidence_records(evidence_id)`（憑據版本）

### 4.2　`product.rule_benefit_inputs`　規則輸入角色

一列代表指定版本中一個具固定業務語意的來源角色。依據 BR-02。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`rule_version_id`|uuid|是|PK、FK1|確定本次使用哪一版輸入契約|
|`input_code`|text|是|PK|識別該版中固定角色，如手術給付基礎|
|`source_kind`|text|是|—|指定有外鍵的來源關係，避免混用決定與受領|
|`value_kind`|text|是|—|決定採用值為數值或代碼，對應既有運算輸入|
|`allow_empty`|boolean|是|—|完成查核後仍無採用資料時是否允許封存|

- PK `(rule_version_id, input_code)`
- FK1 `(rule_version_id)` → `product.benefit_rules(rule_version_id)`（給付規則）

### 4.3　`policy.benefit_input_bindings`　契約給付輸入對應

一列代表一個目標給付的規則角色允許使用的一個來源給付。依據 BR-02。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`coverage_id`|uuid|是|PK、FK1|定位目標投保項次|
|`benefit_ref`|text|是|PK、FK1|區分同項次不同目標給付|
|`rule_version_id`|uuid|是|PK、FK2|目標適用的商品規則版|
|`input_code`|text|是|PK、FK2|同一來源可用於不同用途|
|`source_coverage_id`|uuid|是|PK、FK3|辨識來源的主約、附約或其他承保項次|
|`source_benefit_ref`|text|是|PK、FK3|限定可用的來源給付|

- PK `(coverage_id, benefit_ref, rule_version_id, input_code, source_coverage_id, source_benefit_ref)`
- FK1 `(coverage_id, benefit_ref)` → `policy.coverage_benefits(coverage_id, benefit_ref)`（目標給付）
- FK2 `(rule_version_id, input_code)` → `product.rule_benefit_inputs(rule_version_id, input_code)`（輸入角色）
- FK3 `(source_coverage_id, source_benefit_ref)` → `policy.coverage_benefits(coverage_id, benefit_ref)`（來源給付）

### 4.4　`adjudication.decision_covered_items`　核賠涵蓋明細

一列代表一筆最終核賠決定依一款實際涵蓋的一筆事實版本。依據 BR-03。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`decision_id`|uuid|是|PK、UK1、FK1|所屬核賠決定，含人工覆核後的採認|
|`covered_no`|integer|是|PK|決定內行號，讓下游穩定指向某行|
|`clause_version_id`|uuid|是|UK1、FK2|定位實際適用的條款原文版本|
|`provision_ref`|text|是|UK1|定位該版條、項、款，區別同一給付的不同承擔依據|
|`change_id`|uuid|是|UK1、FK3|定位特定處置、費用行或其他具型別的更正版本|

- PK `(decision_id, covered_no)`，UK1 `(decision_id, clause_version_id, provision_ref, change_id)`
- FK1 `(decision_id)` → `adjudication.claim_decisions(decision_id)`（核定歸屬）
- FK2 `(clause_version_id)` → `product.clause_versions(clause_version_id)`（實際條款版）
- FK3 `(change_id)` → `claim.fact_changes(change_id)`（涵蓋的事實版本）

### 4.5　`adjudication.other_coverage_versions`　他保投保項目版本

一列代表一筆他保保障資料在穩定投保項目歷程中的位置。依據 BR-04。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`other_id`|uuid|是|PK、FK1|連到當次取得的他保原件列，其上保存人、金額、要保時間及得知時間|
|`series_ref`|text|是|UK1|來源系統內含命名空間的投保項目識別，保單號下多給付各別識別|
|`version_no`|integer|是|UK1|同一歷程追加的序號，禁止同次取兩版|
|`benefit_code`|text|是|FK2|這一版歸屬的保障類別，可因分類更正而改變|
|`is_void`|boolean|是|—|明示撤銷，避免將整個歷程回退為上一有效版|

- PK `(other_id)`，UK1 `(series_ref, version_no)`
- FK1 `(other_id)` → `adjudication.other_insurance_coverages(other_id)`（投保原件）
- FK2 `(benefit_code)` → `product.benefit_types(benefit_code)`（保障類別）

### 4.6　`payment.receipt_versions`　實際受領版本

一列代表一筆可獨立更正的實際受領分項在某次登錄的狀態。依據 BR-05。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`receipt_version_id`|uuid|是|PK|讓來源明細固定引用當次受領資料|
|`transfer_ref`|text|是|UK1|具命名空間的受領分項識別，分次或跨分配行分別給鍵|
|`receipt_kind`|text|是|—|明示內部受領或外部先賠，避免漏連付款行時誤判為先賠|
|`recorded_at`|timestamptz|是|UK1|固定晚到或更正資料最早可用的時間|
|`incident_id`|uuid|是|FK1|將受領或先賠限定到實際事故|
|`payer_id`|uuid|是|FK2|區分保險人與自行賠償的責任人|
|`recipient_id`|uuid|是|FK3|辨別實際受領人及異動前後的請求權人|
|`received_at`|timestamptz|是|—|實際受領時點，與匯出時間分開|
|`amount`|numeric(22,4)|是|—|該受領分項確認的原幣金額，撤銷仍保留被撤銷值|
|`currency_code`|text|是|—|限制加總的幣別，換算另存理算步驟|
|`is_void`|boolean|是|—|區分撤銷與有效版本，撤銷後不可重新採原版|

- PK `(receipt_version_id)`，UK1 `(transfer_ref, recorded_at)`
- FK1 `(incident_id)` → `claim.incidents(incident_id)`（相關事故）
- FK2 `(payer_id)` → `party.parties(party_id)`（實際付款方）
- FK3 `(recipient_id)` → `party.parties(party_id)`（實際受領方）

### 4.7　`payment.receipt_payout_lines`　受領對應付款行

一列代表一個內部受領版本所屬的唯一付款分配行。依據 BR-05。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`receipt_version_id`|uuid|是|PK、FK1|每個內部受領分項只歸屬一行，外部先賠不建此列|
|`payment_ref`|text|是|FK2|實際付款識別，同一核定可多次匯出|
|`allocation_id`|uuid|是|FK2|區分一筆付款對應的不同分配行|

- PK `(receipt_version_id)`
- FK1 `(receipt_version_id)` → `payment.receipt_versions(receipt_version_id)`（受領版本）
- FK2 `(payment_ref, allocation_id)` → `payment.payout_lines(payment_ref, allocation_id)`（原付款分配行）

### 4.8　`payment.receipt_evidence`　受領憑據

一列代表一筆受領版本的其中一份證明。依據 BR-05。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`receipt_version_id`|uuid|是|PK、FK1|保留更正前後各自的證據集|
|`evidence_id`|uuid|是|PK、FK2|定位收款、先賠、沖回等一份原始證明|

- PK `(receipt_version_id, evidence_id)`
- FK1 `(receipt_version_id)` → `payment.receipt_versions(receipt_version_id)`（受領版本）
- FK2 `(evidence_id)` → `evidence.evidence_records(evidence_id)`（憑據版本）

### 4.9　`adjudication.run_check_scopes`　理算查核範圍

一列代表一個理算角色的一次有界查詢，空集合也必須留存。依據 BR-06。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`run_id`|uuid|是|PK、FK1、FK2、FK5|關聯本次理算及其得知截止點|
|`input_code`|text|是|PK|定位要查的輸入角色|
|`scope_no`|integer|是|PK|允許同角色分多組、多人或多時段查詢|
|`evidence_id`|uuid|是|FK2|引用本次已取得的查核清單或證明，含查詢規格及摘要|
|`party_id`|uuid|條件|FK3|需要追查受領人、被保險人或既往就醫對象時指定|
|`benefit_code`|text|條件|FK4|跨公司比對時指定同類給付，不能只按人或保單號|
|`event_group_id`|uuid|條件|FK5|必須依某版條款的同次事故範圍查詢時指定|
|`coverage_term_id`|uuid|條件|FK6|查詢保額時固定投保條件版本|
|`amount_type`|text|條件|FK6|與投保條件合用，區分同條件不同保額種類|
|`account_ref`|text|條件|FK7|比對歷史占額或已過帳次數時定位共用額度帳戶|
|`from_at`|timestamptz|條件|—|僅有時間下界時亦可保留，無界為空|
|`until_at`|timestamptz|條件|—|排他上界，依條款及當地時區換算，無界為空|

- PK `(run_id, input_code, scope_no)`
- FK1 `(run_id)` → `adjudication.claim_calculations(run_id)`（本次理算）
- FK2 `(run_id, evidence_id)` → `adjudication.run_evidence(run_id, evidence_id)`（同次查核佐證）
- FK3 `(party_id)` → `party.parties(party_id)`（查詢對象）
- FK4 `(benefit_code)` → `product.benefit_types(benefit_code)`（查詢給付類別）
- FK5 `(run_id, event_group_id)` → `adjudication.run_event_groups(run_id, event_group_id)`（本次事故群組）
- FK6 `(coverage_term_id, amount_type)` → `policy.coverage_amounts(coverage_term_id, amount_type)`（保額範圍）
- FK7 `(account_ref)` → `adjudication.limit_accounts(account_ref)`（額度帳戶）

### 4.10　`adjudication.run_benefit_sources`　決定查核明細

一列代表查到的一筆整體決定。依據 BR-07。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`run_id`|uuid|是|PK、FK1、FK2|定位理算及截止點|
|`input_code`|text|是|PK、FK1、FK2|限定本次角色，區別同一來源的不同用途|
|`scope_no`|integer|是|PK、FK1|保留這一筆被哪一組查詢找到|
|`source_decision_id`|uuid|是|PK、FK3|保留整體決定的資格或金額版本，包含拒賠|
|`item_no`|integer|條件|FK2|採用才填，與理算及角色共同指向運算輸入行|
|`excluded_reason`|text|條件|—|排除才填，說明為何未納入計算|

- PK `(run_id, input_code, scope_no, source_decision_id)`
- FK1 `(run_id, input_code, scope_no)` → `adjudication.run_check_scopes(run_id, input_code, scope_no)`（查詢範圍）
- FK2 `(run_id, input_code, item_no)` → `adjudication.calculation_inputs(run_id, input_code, item_no)`（採用的運算行）
- FK3 `(source_decision_id)` → `adjudication.decision_seals(decision_id)`（已封存決定）
- 僅對已採用行限制 `(run_id, input_code, source_decision_id)` 唯一。排除行不受此部分索引限制。

### 4.11　`adjudication.run_covered_items`　核給範圍查核明細

一列代表查到的一筆核給涵蓋明細。依據 BR-07。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`run_id`|uuid|是|PK、FK1、FK2|定位理算及截止點|
|`input_code`|text|是|PK、FK1、FK2|限定本次角色，區別同一來源的不同用途|
|`scope_no`|integer|是|PK、FK1|保留這一筆被哪一組查詢找到|
|`source_decision_id`|uuid|是|PK、FK3、FK4|明細所屬已封存決定|
|`covered_no`|integer|是|PK、FK4|確定實際涵蓋哪個處置或費用版本|
|`item_no`|integer|條件|FK2|採用才填，與理算及角色共同指向運算輸入行|
|`excluded_reason`|text|條件|—|排除才填，說明為何未納入計算|

- PK `(run_id, input_code, scope_no, source_decision_id, covered_no)`
- FK1 `(run_id, input_code, scope_no)` → `adjudication.run_check_scopes(run_id, input_code, scope_no)`（查詢範圍）
- FK2 `(run_id, input_code, item_no)` → `adjudication.calculation_inputs(run_id, input_code, item_no)`（採用的運算行）
- FK3 `(source_decision_id)` → `adjudication.decision_seals(decision_id)`（已封存決定）
- FK4 `(source_decision_id, covered_no)` → `adjudication.decision_covered_items(decision_id, covered_no)`（核給明細）
- 僅對已採用行限制 `(run_id, input_code, source_decision_id, covered_no)` 唯一。排除行不受此部分索引限制。

### 4.12　`adjudication.run_received_amounts`　受領或先賠查核明細

一列代表查到的一筆受領版本，角色區分內部受領及外部先賠。依據 BR-07。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`run_id`|uuid|是|PK、FK1、FK2|定位理算及截止點|
|`input_code`|text|是|PK、FK1、FK2|限定本次角色，區別同一來源的不同用途|
|`scope_no`|integer|是|PK、FK1|保留這一筆被哪一組查詢找到|
|`receipt_version_id`|uuid|是|PK、FK3|分次受領不相互覆蓋，受領更正另立版本|
|`item_no`|integer|條件|FK2|採用才填，與理算及角色共同指向運算輸入行|
|`excluded_reason`|text|條件|—|排除才填，說明為何未納入計算|

- PK `(run_id, input_code, scope_no, receipt_version_id)`
- FK1 `(run_id, input_code, scope_no)` → `adjudication.run_check_scopes(run_id, input_code, scope_no)`（查詢範圍）
- FK2 `(run_id, input_code, item_no)` → `adjudication.calculation_inputs(run_id, input_code, item_no)`（採用的運算行）
- FK3 `(receipt_version_id)` → `payment.receipt_versions(receipt_version_id)`（受領版本）
- 僅對已採用行限制 `(run_id, input_code, receipt_version_id)` 唯一。排除行不受此部分索引限制。

### 4.13　`adjudication.run_other_coverages`　他保投保查核明細

一列代表查到的一筆他保投保版本，付款為零也能入選。依據 BR-07。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`run_id`|uuid|是|PK、FK1、FK2|定位理算及截止點|
|`input_code`|text|是|PK、FK1、FK2|限定本次角色，區別同一來源的不同用途|
|`scope_no`|integer|是|PK、FK1|保留這一筆被哪一組查詢找到|
|`other_id`|uuid|是|PK、FK3|保留參與或排除的投保版本，可接既有分攤結果|
|`item_no`|integer|條件|FK2|採用才填，與理算及角色共同指向運算輸入行|
|`excluded_reason`|text|條件|—|排除才填，說明為何未納入計算|

- PK `(run_id, input_code, scope_no, other_id)`
- FK1 `(run_id, input_code, scope_no)` → `adjudication.run_check_scopes(run_id, input_code, scope_no)`（查詢範圍）
- FK2 `(run_id, input_code, item_no)` → `adjudication.calculation_inputs(run_id, input_code, item_no)`（採用的運算行）
- FK3 `(other_id)` → `adjudication.other_coverage_versions(other_id)`（他保投保版本）
- 僅對已採用行限制 `(run_id, input_code, other_id)` 唯一。排除行不受此部分索引限制。

### 4.14　`adjudication.run_amount_movements`　保額異動查核明細

一列代表查到的一筆耗用、復額、沖回或調整。依據 BR-07。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`run_id`|uuid|是|PK、FK1、FK2|定位理算及截止點|
|`input_code`|text|是|PK、FK1、FK2|限定本次角色，區別同一來源的不同用途|
|`scope_no`|integer|是|PK、FK1|保留這一筆被哪一組查詢找到|
|`movement_id`|uuid|是|PK、FK3|固定實際異動，避免以最新餘額重播歷史|
|`item_no`|integer|條件|FK2|採用才填，與理算及角色共同指向運算輸入行|
|`excluded_reason`|text|條件|—|排除才填，說明為何未納入計算|

- PK `(run_id, input_code, scope_no, movement_id)`
- FK1 `(run_id, input_code, scope_no)` → `adjudication.run_check_scopes(run_id, input_code, scope_no)`（查詢範圍）
- FK2 `(run_id, input_code, item_no)` → `adjudication.calculation_inputs(run_id, input_code, item_no)`（採用的運算行）
- FK3 `(movement_id)` → `adjudication.coverage_amount_movements(movement_id)`（保額異動）
- 僅對已採用行限制 `(run_id, input_code, movement_id)` 唯一。排除行不受此部分索引限制。

### 4.15　`adjudication.run_scope_facts`　查核範圍事實明細

一列代表依查核條件找到的事實版本，含未申請的住院。依據 BR-07。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`run_id`|uuid|是|PK、FK1、FK2|定位理算及截止點|
|`input_code`|text|是|PK、FK1、FK2|限定本次角色，區別同一來源的不同用途|
|`scope_no`|integer|是|PK、FK1|保留這一筆被哪一組查詢找到|
|`change_id`|uuid|是|PK、FK3|限定具體歷史版本，採用時另驗既有事實清單|
|`item_no`|integer|條件|FK2|採用才填，與理算及角色共同指向運算輸入行|
|`excluded_reason`|text|條件|—|排除才填，說明為何未納入計算|

- PK `(run_id, input_code, scope_no, change_id)`
- FK1 `(run_id, input_code, scope_no)` → `adjudication.run_check_scopes(run_id, input_code, scope_no)`（查詢範圍）
- FK2 `(run_id, input_code, item_no)` → `adjudication.calculation_inputs(run_id, input_code, item_no)`（採用的運算行）
- FK3 `(change_id)` → `claim.fact_changes(change_id)`（事實版本）
- 僅對已採用行限制 `(run_id, input_code, change_id)` 唯一。排除行不受此部分索引限制。

### 4.16　`adjudication.run_hold_inputs`　占額查核明細

一列代表查到的一次占額狀態。依據 BR-07。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`run_id`|uuid|是|PK、FK1、FK2|定位理算及截止點|
|`input_code`|text|是|PK、FK1、FK2|限定本次角色，區別同一來源的不同用途|
|`scope_no`|integer|是|PK、FK1|保留這一筆被哪一組查詢找到|
|`hold_id`|uuid|是|PK、FK3|辨識保留的那一項權利|
|`recorded_at`|timestamptz|是|PK、FK3|固定當時可見的占額事件|
|`item_no`|integer|條件|FK2|採用才填，與理算及角色共同指向運算輸入行|
|`excluded_reason`|text|條件|—|排除才填，說明為何未納入計算|

- PK `(run_id, input_code, scope_no, hold_id, recorded_at)`
- FK1 `(run_id, input_code, scope_no)` → `adjudication.run_check_scopes(run_id, input_code, scope_no)`（查詢範圍）
- FK2 `(run_id, input_code, item_no)` → `adjudication.calculation_inputs(run_id, input_code, item_no)`（採用的運算行）
- FK3 `(hold_id, recorded_at)` → `adjudication.limit_hold_events(hold_id, recorded_at)`（占額歷程）
- 僅對已採用行限制 `(run_id, input_code, hold_id, recorded_at)` 唯一。排除行不受此部分索引限制。

### 4.17　`adjudication.run_posting_inputs`　額度過帳查核明細

一列代表查到的一筆額度增減。依據 BR-07。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`run_id`|uuid|是|PK、FK1、FK2|定位理算及截止點|
|`input_code`|text|是|PK、FK1、FK2|限定本次角色，區別同一來源的不同用途|
|`scope_no`|integer|是|PK、FK1|保留這一筆被哪一組查詢找到|
|`decision_id`|uuid|是|PK、FK3|指定產生過帳的決定|
|`account_ref`|text|是|PK、FK3|區分同一決定影響的不同額度或次數|
|`item_no`|integer|條件|FK2|採用才填，與理算及角色共同指向運算輸入行|
|`excluded_reason`|text|條件|—|排除才填，說明為何未納入計算|

- PK `(run_id, input_code, scope_no, decision_id, account_ref)`
- FK1 `(run_id, input_code, scope_no)` → `adjudication.run_check_scopes(run_id, input_code, scope_no)`（查詢範圍）
- FK2 `(run_id, input_code, item_no)` → `adjudication.calculation_inputs(run_id, input_code, item_no)`（採用的運算行）
- FK3 `(decision_id, account_ref)` → `adjudication.limit_movements(decision_id, account_ref)`（額度過帳）
- 僅對已採用行限制 `(run_id, input_code, decision_id, account_ref)` 唯一。排除行不受此部分索引限制。

### 4.18　`settlement.interest_archives`　利息理算封存

一列代表一次延滯利息理算的獨立重播依據。依據 BR-08。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`calculation_id`|uuid|是|PK、FK1|沿用利息理算主鍵，經該表回查期限與分配|
|`rule_version_id`|uuid|是|FK2|固定實際執行的計息規則版本，不跟隨現在版本|
|`knowledge_at`|timestamptz|是|—|排除結算後才登錄的退匯及沖回|
|`engine_hash`|text|是|—|核對可重現的執行器內容|
|`input_hash`|text|是|—|核對截止點、資料清單、付款、條款及分段依據|
|`output_hash`|text|是|—|核對原始試算結果及區段，與人工裁量分離|

- PK `(calculation_id)`
- FK1 `(calculation_id)` → `settlement.late_interest_calculations(calculation_id)`（利息理算）
- FK2 `(rule_version_id)` → `product.calculation_rule_versions(rule_version_id)`（利息規則版本）

### 4.19　`settlement.interest_payment_sources`　計息採用付款

一列代表一次計息採用的一筆付款，分配鍵來自利息理算。依據 BR-08。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`calculation_id`|uuid|是|PK、FK1|沿利息理算取得本次分配，避免重存分配鍵|
|`payment_ref`|text|是|PK、FK2|與該分配共同定位原付款行，按登錄時間查適用沖回|

- PK `(calculation_id, payment_ref)`
- FK1 `(calculation_id)` → `settlement.interest_archives(calculation_id)`（計息截止點）
- FK2 `(payment_ref)` → `payment.payouts(payment_ref)`（付款）

### 4.20　`settlement.interest_return_sources`　計息採用退匯

一列代表一次計息採用的一次銀行退回，分配鍵來自利息理算。依據 BR-08。

|欄位|型別|必要|鍵組|用途與必要性|
|---|---|---|---|---|
|`calculation_id`|uuid|是|PK、FK1|限定本次計息使用的分配與截止點|
|`return_id`|uuid|是|PK、FK2|找回實際退匯及其本金、利息分段依據|

- PK `(calculation_id, return_id)`
- FK1 `(calculation_id)` → `settlement.interest_archives(calculation_id)`（計息截止點）
- FK2 `(return_id)` → `payment.payment_returns(return_id)`（逐次退匯）

### 4.21　既有付款事件補欄

|表|欄位|型別|必要|用途與必要性|
|---|---|---|---|---|
|payment.payouts　付款|recorded_at|timestamptz|是|匯出何時可知，與 paid_on 分開。|
|payment.payment_returns　逐次退匯|recorded_at|timestamptz|是|退匯何時可知，與 returned_on 分開。|
|payment.payout_reversals　付款沖回|recorded_at|timestamptz|是|沖回何時可知，與 reversed_on 分開。|

<a id="normal"></a>
## 5　候選鍵與正規化證據

上節各表欄位即關聯屬性集合。下表每個鍵都決定該表其餘所有欄位，鍵的聯集為全部主屬性。列有兩個鍵者，以第一組作 PK，保留穩定行號或識別碼供外部引用，第二組作不可空的業務唯一鍵。只有一組鍵時直接使用該最小識別。多值證據、版本、分次受領與候選按列保存，各欄原子化。日期、金額及當事人得隨更正版本改變。未假設不同版本共享可修正欄位的值。

|表|候選鍵（第一組為 PK）|非主屬性|完整相依檢查|
|---|---|---|---|
|rule_release_events　規則發布事件|`(rule_version_id, event_kind)`、`(rule_version_id, recorded_at)`|actor_ref, evidence_id|BR-01，所有候選鍵均完整決定非主屬性，3NF 通過|
|rule_benefit_inputs　規則輸入角色|`(rule_version_id, input_code)`|source_kind, value_kind, allow_empty|BR-02，所有候選鍵均完整決定非主屬性，3NF 通過|
|benefit_input_bindings　契約給付輸入對應|`(coverage_id, benefit_ref, rule_version_id, input_code, source_coverage_id, source_benefit_ref)`|無|BR-02，全為主屬性，3NF 通過|
|decision_covered_items　核賠涵蓋明細|`(decision_id, covered_no)`、`(decision_id, clause_version_id, provision_ref, change_id)`|無|BR-03，全為主屬性，3NF 通過|
|other_coverage_versions　他保投保項目版本|`(other_id)`、`(series_ref, version_no)`|benefit_code, is_void|BR-04，所有候選鍵均完整決定非主屬性，3NF 通過|
|receipt_versions　實際受領版本|`(receipt_version_id)`、`(transfer_ref, recorded_at)`|receipt_kind, incident_id, payer_id, recipient_id, received_at, amount, currency_code, is_void|BR-05，所有候選鍵均完整決定非主屬性，3NF 通過|
|receipt_payout_lines　受領對應付款行|`(receipt_version_id)`|payment_ref, allocation_id|BR-05，所有候選鍵均完整決定非主屬性，3NF 通過|
|receipt_evidence　受領憑據|`(receipt_version_id, evidence_id)`|無|BR-05，全為主屬性，3NF 通過|
|run_check_scopes　理算查核範圍|`(run_id, input_code, scope_no)`|evidence_id, party_id, benefit_code, event_group_id, coverage_term_id, amount_type, account_ref, from_at, until_at|BR-06，所有候選鍵均完整決定非主屬性，3NF 通過|
|run_benefit_sources　決定查核明細|`(run_id, input_code, scope_no, source_decision_id)`|item_no, excluded_reason|BR-07，所有候選鍵均完整決定非主屬性，3NF 通過|
|run_covered_items　核給範圍查核明細|`(run_id, input_code, scope_no, source_decision_id, covered_no)`|item_no, excluded_reason|BR-07，所有候選鍵均完整決定非主屬性，3NF 通過|
|run_received_amounts　受領或先賠查核明細|`(run_id, input_code, scope_no, receipt_version_id)`|item_no, excluded_reason|BR-07，所有候選鍵均完整決定非主屬性，3NF 通過|
|run_other_coverages　他保投保查核明細|`(run_id, input_code, scope_no, other_id)`|item_no, excluded_reason|BR-07，所有候選鍵均完整決定非主屬性，3NF 通過|
|run_amount_movements　保額異動查核明細|`(run_id, input_code, scope_no, movement_id)`|item_no, excluded_reason|BR-07，所有候選鍵均完整決定非主屬性，3NF 通過|
|run_scope_facts　查核範圍事實明細|`(run_id, input_code, scope_no, change_id)`|item_no, excluded_reason|BR-07，所有候選鍵均完整決定非主屬性，3NF 通過|
|run_hold_inputs　占額查核明細|`(run_id, input_code, scope_no, hold_id, recorded_at)`|item_no, excluded_reason|BR-07，所有候選鍵均完整決定非主屬性，3NF 通過|
|run_posting_inputs　額度過帳查核明細|`(run_id, input_code, scope_no, decision_id, account_ref)`|item_no, excluded_reason|BR-07，所有候選鍵均完整決定非主屬性，3NF 通過|
|interest_archives　利息理算封存|`(calculation_id)`|rule_version_id, knowledge_at, engine_hash, input_hash, output_hash|BR-08，所有候選鍵均完整決定非主屬性，3NF 通過|
|interest_payment_sources　計息採用付款|`(calculation_id, payment_ref)`|無|BR-08，全為主屬性，3NF 通過|
|interest_return_sources　計息採用退匯|`(calculation_id, return_id)`|無|BR-08，全為主屬性，3NF 通過|

以上採每表候選鍵決定其餘屬性的函數相依集合。對每張表枚舉子集求閉包，驗證沒有較小的候選鍵或非主屬性只依賴部分鍵，依所列假設符合 2NF 與 3NF。資料缺漏、條件式相依及時間區間需另外驗證。這次建立獨立的事實與關係，未假設一張涵蓋所有業務的原始大表。

- 若在計息來源行重存 allocation_id，則 calculation_id 已能決定 allocation_id，對複合鍵形成部分相依。改從原利息理算讀取。交集 calculation_id 決定理算端，對有來源的原列可無損接回，該相依仍保留。
- 同理，既有理算已決定規則版本及得知時點，查核行只留 run_id。查無資料從範圍列出發做左連接，不因沒有候選而消失。
- 投保版本不重存原件上的被保險人、要保日與保額。other_id 決定原件列，依同鍵可接回該版。若保單下有多項給付，來源系統須逐項提供版本原件，不能把整張保單金額複製成每項保額。
- 部分唯一索引只限制採用列。排除資料的 item_no 為空，無法當全表鍵。核給範圍與決定允許多對多的事實關係，同日不同手術不以日期去重。
- 三個新增的 recorded_at 分別依賴各自的付款、退匯、沖回事件完整鍵。舊核心其餘表的函數相依未在本次逐一重證。


<a id="review"></a>
## 6　封存、更正與追查

### 一次執行的順序

1. 選定條款與批註、保障項目及商品規則。依業務適用日檢查有效區間，以 knowledge_at 檢查發布與撤回。原件包含公式、運算順序、取整、判準、相依外部表版及摘要。零版、多版、缺原件或疑義均列人工處理。
2. 固定查詢的對象、保障、事故群組、額度帳戶及時間範圍。取得具名查核證明後才設定得知截止點。事後產生的執行日誌不得倒填。既有 run_evidence 可存多份原件，範圍的 evidence_id 指向該次照會或彙整證明。
3. 逐筆列候選。已採用填 item_no，排除填 excluded_reason。未建範圍代表尚未查，查無須有範圍及證明。同一範圍有採用和排除時，摘要為 USED，兩種明細均保留。allow_empty 僅允許查明後沒有採用行。
4. 規則引擎保存輸入、步驟、運算元與結論。先備妥候選及來源，再寫 run_archives。人工覆核可依法更改判斷，先記 claim_decisions 與實際涵蓋行，再寫 decision_seals。未知、補件及拒賠必須分開。
5. 分配與付款獨立。先存受領版本、內部付款行對應和各份證明，外部先賠則無內部付款行。各命名空間的分項鍵須穩定。更正與撤銷均以新版本追加。每一截止點按分項取最後可見版本，再判斷是否撤銷。不得先過濾撤銷列，否則會錯用舊版。DECISION 與 COVERED 排除截止點已被取代的核賠決定。RECEIPT 仍可透過原付款行追到舊決定，該決定被更正不會自動撤銷收款。
6. 計息先建 late_interest_calculations，再於同一交易保存 interest_archives、付款和退匯來源，最後作利息決定。付款、退匯與沖回依登錄時刻和分段業務日各自篩選。重播使用原計息規則包的 artifact_ref、原時間及原件。重新理算使用新鍵、當時可用的版本和新清單。
7. 歷史重播逐一比較執行器、規則、輸入、輸出摘要，例外授權與人工決定另查。新資料只產生重審候選。已付款差額須經重新核定、分配與結算，不可直接改舊金流。

### 追查入口與輸出

|查詢或檢核|用途|
|---|---|
|v_role_candidates、run_benefit_checks|各候選表以型別合併後，按理算、角色、範圍推導摘要。精確來源鍵回各候選表查詢。|
|v_input_violations、v_decision_source_errors、v_version_source_errors|查漏查角色、未綁輸入、型別、他人決定、未封存決定、舊版本或不相符的範圍。列入封存前檢核。|
|v_selected_decisions|由整筆決定、經核給明細或實際受領回到真正使用該決定的 run_id。原始憑據以候選父鍵為準。|
|v_hold_conversion_errors|同一額度帳戶及決定下，把轉入 POSTED 前的占額相加。大於正向過帳或缺前次狀態時阻擋。POSTED 或 RELEASED 後不得再追加狀態。只支援整筆轉銷，部分轉銷先拆具獨立來源的權利分項。|
|v_rule_scope_hits|依受領與他保投保的舊、新範圍聯集，以及保額、占額與過帳找舊理算。先保守列出，重審前再核定是否實際影響。|
|v_binding_targets|從新封存決定回查所有可能目標。保留目標尚無審理單元的列。相同金額的新決定也要列入。|
|v_rule_impacts、v_rule_unrouted|擴充既有事故、事實、保單及額度的追查圖。按事件與單元去重，另列未命中新入口的事件供檢查。占額按 hold_id 彙整，具體狀態沿事件時間查回。|
|v_interest_source_errors、v_interest_rechecks|核對計息版本及同分配的付款、退匯清單。已知且業務日不晚於計息截止日的行須完整列入。清單包含已沖回的原付款，實際本金依分段時點認定。晚登錄的金流按分配與原利息期間找候選。|

**具體查詢方式**　給定失能受領更正版本，以 `kind = 'RECEIPT'` 和該版本 ID 查 `claim.v_rule_scope_hits` 及 `claim.v_rule_impacts`，分別取得直接候選理算和遞迴審理單元。精確採用關係由相同 transfer_ref 的歷版接 `run_received_amounts` 且 `item_no is not null`。晚到他保使用 OTHER_COVERAGE 與 other_id，復額使用 AMOUNT 與 movement_id。新來源決定用 DECISION 並查 v_binding_targets 的空單元。沒有受影響單元與未能定位要分開覆核。

### 安全整合邊界

下列項目仍需由核心與引擎整合完成。這份靜態設計不代表生產系統已具備全部保證。

- 發布服務須驗商品、條款、角色、契約映射及相依環，鎖定版本後凍結完整規則包。多次試算要有明確版本。驗證憑據來源、摘要、規則包完整性及使用授權。保留與原決定不同的追溯版本。
- 同一組輸入角色明確約定單筆、加總、取大或擇一。資料庫驗證關係鍵，引擎另驗來源值、款次、當日手術、同一事故、額度、混幣及跨角色重算。當適用「已支付」或「已受領」，核給涵蓋行仍須搭配實付證據，不得只依決定總額。
- 實際受領資料透過同一寫入服務一次完成。必須核對付款人、受領人、證明、分項、幣別與付款行上限。外部先賠必須有外部履行證明及必要的例外約定。禁止因漏建內部付款對應就視為外部先賠。若證據允許一筆交易橫跨多項，先分項並驗總額。
- 限制直接寫入、禁止 TRUNCATE。新增表納入原有 manifest、授權及隔離檢核。追加觸發器防直接改刪，受領子列在被封存的理算引用後鎖定，仍須限制此前的補寫及既有契約映射異動。事件登錄時間由受信任服務產生，禁止回填。對受領分項、他保版本、額度帳戶及封存主鍵串行寫入，並重試序列化衝突。應驗版本順序與占額終態不可重複轉銷。
- 舊 `coordinate11`、`verify13`、`protect_rule17` 與 `check_interest7` 等仍在基線。切換前須將固定扣抵與現況金流投影改為角色及原封存來源，重播不得用今天的 v_payment_parts。資料品質、完整性、人員授權及分配守恆仍保留。新增檢視表是額外查詢入口，原有候選報表不會自動改讀。
- 待查清單須與既有 v_unrouted23 及 v_candidates23 合用。原本從未有查核範圍的外部新事件，須依人、保單、標的及授權範圍另找可能尚未建案的保障，無法辨識時列人工查找。不能據此保證所有外部資料已到齊或零漏列。

### 既有核心的其他整合項目

|原反證|規則引擎|資料庫、領域服務應負責|處置|
|---|---|---|---|
|百分比衍生給付|決定比例、基礎、上限、扣抵、四捨五入|保存輸入來源、結果、版本及下游關聯|採用本稿的核給明細。將來源依賴從四種協調模式解開。|
|物件型寵物醫療|指定院、疾病、轉診文件、十四日及給付次數|按已採用就醫版對應標的，分清實際受診對象與飼主，分開就醫型態與受診類別|修改 [check_run_context](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L18819-L18828)、[review7](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L18081-L18088) 及 [v_receipt_care](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17577-L17594)。不能把人身驗證全部移除。|
|抵押權優先|代繳資格、通知期限及順位演算|核對核定權利、分配行與實付沖抵。抵押權人兼具其他受益權時保留各權利來源|[mortgage_check15](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21700-L21746) 拆開。另需權利至分配、付款行的沖抵關係。單靠引擎無法防止分錯人。|
|跨幣實支|選匯率日、幣別換算和取整|逐行留原幣、案件幣金額及匯率原件，僅同幣加總比較|[review7](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L18089-L18091) 應改用案件幣認列額。這是費用資料缺口。|
|他保異動漏列|重算受影響利益|追查歷版與新版收據行的聯集，涵蓋只提出申請的單元，並記錄每行的待查結果|改 [v_impacted_units23](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21393-L21407) 的申請行分支。新設來源紀錄不會自動補齊這段。|
|手術必要資料|按條款宣告所需部位及場次，未知時補件|保留對應處置版本與就醫，確保已採用資料不變|[session_check15](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21655-L21668) 保留歸屬檢查。不得一律要求所有醫療處置都有部位。|
|退匯與利息重現|決定是否起息、歸責、利率、天數|銀行退回日、系統登錄時刻分開，利息計算須固定採用的退匯行|[payment_returns](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17149-L17172) 與 [late_interest_calculations](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15785-L15796) 採本稿計息來源表，舊檢核待整合。|
|未申請額度占用|判斷哪項權利、何時占用多少|保留轉入過帳的分攤數量、同帳戶及上限，防重複釋放|[check_holds13](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19426-L19452) 要核對逐筆沖抵。不可僅檢查存在正額過帳。|

### v0.1.9 切換清單

|物件|目前行為與改造方向|
|---|---|
|[validate_claim_chain](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17025-L17035)、[protect_rule17](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L18007-L18029)|目前核對日期和商品，且主要在首次使用後才阻止補寫規則子表。新增明確發布門檻及撤回語意。|
|[guard11](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19230-L19253)、[coordinate11](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19275-L19312)、v_prior_awards|保留封存、契約歸屬、有效版本及來源檢核。移出固定扣抵公式與「僅正額可為來源」的全域限制。四種協調模式仍可由舊商品引擎實作。|
|[verify13](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19498-L19564)、benefit_coordination_rules|拆開選擇權合法性和公式判斷。移除全域模式依賴前，同步處理 EXCLUSIVE 選擇檢核、停用模組限制與 protect_rule17 的引用。|
|[check_inputs23](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L20973-L21009)、[run_archives](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L20931-L20944)|現有核對聚焦事實清單，新角色、來源值與執行原件要一併驗證。保留 run_fact_checks，避免將決定當成事故更正。|
|[v_unit_edges23](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21284-L21303)、v_impacted_units23、v_impacted_decisions22|改讀新來源表。另建立潛在影響查詢，涵蓋無正額、未曾採用及尚無理算的單元。直接採用與保守候選分開呈現。|
|[check_interest7](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17918-L17985)、[check_holds13](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19426-L19452)、[mortgage_check15](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21700-L21746)|引擎負責計息資格、期間算法、順位與額度政策。資料庫繼續驗證付款切點、來源時效、金額上限、重複過帳與分配守恆。|

**同版對照。** 壽險版也有 [規則定義](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L12112-L12180)、[發布保護](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L15733-L15755)、[跨項目協調](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L16952-L17005)、[來源封存](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L18231-L18330) 與 [影響圖](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L18487-L18506)。寵物與商火抵押情境只適用通用版。

<a id="ddl"></a>
## 7　PostgreSQL 18 擴充 DDL

**只適用空白基線的設計整合。** 基線需啟用完整相依模組。先選一份核心完整 DDL，再選下列對應版本的一段標的檢視表，最後使用共用段。規則擴充並非可對既有資料直接執行的遷移檔。既有金流不能用部署時間充當歷史登錄時間。原件不足、時點未知或尚無來源關係的舊案保留原樣並列為無法完整重播。

原 `policy.benefit_dependencies` 的五欄對應可於確認角色後，遷至 `policy.benefit_input_bindings`，新鍵再含 input_code。舊 `calculation_prior_awards.line_no` 是結果行，不能直接當成輸入行。只有取得來源證明後，才能轉入新採用明細。舊結構保留讀取至歷史重播驗收完成。舊五表草案的 `run_benefit_checks` 在本稿改由同名檢視表推導，不可先套用舊草案。

參照 [PostgreSQL 18 約束](https://www.postgresql.org/docs/18/ddl-constraints.html)、[部分索引](https://www.postgresql.org/docs/18/indexes-partial.html)及 [Mermaid ER 圖語法](https://mermaid.js.org/syntax/entityRelationshipDiagram.html)。

### 二擇一　通用版，以承保標的為鍵

```sql
create view claim.v_rule_subjects with (security_invoker=true) as
select review_unit_id, subject_id as subject_key from claim.claim_review_units;
```

### 二擇一　壽險精簡版，以當事人為鍵

```sql
create view claim.v_rule_subjects with (security_invoker=true) as
select review_unit_id, party_id as subject_key from claim.claim_review_units;
```

### 兩版共用段

```sql
create table product.rule_release_events (
  rule_version_id uuid not null,
  event_kind text not null check (btrim(event_kind) <> ''),
  recorded_at timestamptz not null check (isfinite(recorded_at)),
  actor_ref text not null check (btrim(actor_ref) <> ''),
  evidence_id uuid not null,
  primary key (rule_version_id, event_kind),
  unique (rule_version_id, recorded_at),
  foreign key (rule_version_id) references product.calculation_rule_versions (rule_version_id) on delete restrict,
  foreign key (evidence_id) references evidence.evidence_records (evidence_id) on delete restrict,
  check (event_kind in ('PUBLISH','WITHDRAW'))
);

create table product.rule_benefit_inputs (
  rule_version_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  source_kind text not null check (btrim(source_kind) <> ''),
  value_kind text not null check (btrim(value_kind) <> ''),
  allow_empty boolean not null,
  primary key (rule_version_id, input_code),
  foreign key (rule_version_id) references product.benefit_rules (rule_version_id) on delete restrict,
  check (source_kind in ('DECISION','COVERED','RECEIPT','ADVANCE','OTHER','AMOUNT','FACT','HOLD','POSTING')),
  check (value_kind in ('NUMBER','CODE'))
);

create table policy.benefit_input_bindings (
  coverage_id uuid not null,
  benefit_ref text not null check (btrim(benefit_ref) <> ''),
  rule_version_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  source_coverage_id uuid not null,
  source_benefit_ref text not null check (btrim(source_benefit_ref) <> ''),
  primary key (coverage_id, benefit_ref, rule_version_id, input_code, source_coverage_id, source_benefit_ref),
  foreign key (coverage_id, benefit_ref) references policy.coverage_benefits (coverage_id, benefit_ref) on delete restrict,
  foreign key (rule_version_id, input_code) references product.rule_benefit_inputs (rule_version_id, input_code) on delete restrict,
  foreign key (source_coverage_id, source_benefit_ref) references policy.coverage_benefits (coverage_id, benefit_ref) on delete restrict,
  check ((coverage_id, benefit_ref) <> (source_coverage_id, source_benefit_ref))
);

create index ix_benefit_input_bindings on policy.benefit_input_bindings (source_coverage_id, source_benefit_ref);

create table adjudication.decision_covered_items (
  decision_id uuid not null,
  covered_no integer not null check (covered_no > 0),
  clause_version_id uuid not null,
  provision_ref text not null check (btrim(provision_ref) <> ''),
  change_id uuid not null,
  primary key (decision_id, covered_no),
  unique (decision_id, clause_version_id, provision_ref, change_id),
  foreign key (decision_id) references adjudication.claim_decisions (decision_id) on delete restrict,
  foreign key (clause_version_id) references product.clause_versions (clause_version_id) on delete restrict,
  foreign key (change_id) references claim.fact_changes (change_id) on delete restrict
);

create index ix_decision_covered_items on adjudication.decision_covered_items (change_id, decision_id);

create table adjudication.other_coverage_versions (
  other_id uuid not null,
  series_ref text not null check (btrim(series_ref) <> ''),
  version_no integer not null check (version_no > 0),
  benefit_code text not null check (btrim(benefit_code) <> ''),
  is_void boolean not null,
  primary key (other_id),
  unique (series_ref, version_no),
  foreign key (other_id) references adjudication.other_insurance_coverages (other_id) on delete restrict,
  foreign key (benefit_code) references product.benefit_types (benefit_code) on delete restrict
);

create table payment.receipt_versions (
  receipt_version_id uuid not null default uuidv7(),
  transfer_ref text not null check (btrim(transfer_ref) <> ''),
  receipt_kind text not null check (btrim(receipt_kind) <> ''),
  recorded_at timestamptz not null check (isfinite(recorded_at)),
  incident_id uuid not null,
  payer_id uuid not null,
  recipient_id uuid not null,
  received_at timestamptz not null check (isfinite(received_at)),
  amount numeric(22,4) not null,
  currency_code text not null check (btrim(currency_code) <> ''),
  is_void boolean not null,
  primary key (receipt_version_id),
  unique (transfer_ref, recorded_at),
  foreign key (incident_id) references claim.incidents (incident_id) on delete restrict,
  foreign key (payer_id) references party.parties (party_id) on delete restrict,
  foreign key (recipient_id) references party.parties (party_id) on delete restrict,
  check (received_at <= recorded_at),
  check (amount > 0 and amount < 'Infinity'::numeric)
);

create index ix_receipt_versions on payment.receipt_versions (incident_id, recipient_id, recorded_at);

create table payment.receipt_payout_lines (
  receipt_version_id uuid not null,
  payment_ref text not null check (btrim(payment_ref) <> ''),
  allocation_id uuid not null,
  primary key (receipt_version_id),
  foreign key (receipt_version_id) references payment.receipt_versions (receipt_version_id) on delete restrict,
  foreign key (payment_ref, allocation_id) references payment.payout_lines (payment_ref, allocation_id) on delete restrict
);

create index ix_receipt_payout_lines on payment.receipt_payout_lines (payment_ref, allocation_id);

create table payment.receipt_evidence (
  receipt_version_id uuid not null,
  evidence_id uuid not null,
  primary key (receipt_version_id, evidence_id),
  foreign key (receipt_version_id) references payment.receipt_versions (receipt_version_id) on delete restrict,
  foreign key (evidence_id) references evidence.evidence_records (evidence_id) on delete restrict
);

create table adjudication.run_check_scopes (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  evidence_id uuid not null,
  party_id uuid,
  benefit_code text check (btrim(benefit_code) <> ''),
  event_group_id uuid,
  coverage_term_id uuid,
  amount_type text check (btrim(amount_type) <> ''),
  account_ref text check (btrim(account_ref) <> ''),
  from_at timestamptz check (isfinite(from_at)),
  until_at timestamptz check (isfinite(until_at)),
  primary key (run_id, input_code, scope_no),
  foreign key (run_id) references adjudication.claim_calculations (run_id) on delete restrict,
  foreign key (run_id, evidence_id) references adjudication.run_evidence (run_id, evidence_id) on delete restrict,
  foreign key (party_id) references party.parties (party_id) on delete restrict,
  foreign key (benefit_code) references product.benefit_types (benefit_code) on delete restrict,
  foreign key (run_id, event_group_id) references adjudication.run_event_groups (run_id, event_group_id) on delete restrict,
  foreign key (coverage_term_id, amount_type) references policy.coverage_amounts (coverage_term_id, amount_type) on delete restrict,
  foreign key (account_ref) references adjudication.limit_accounts (account_ref) on delete restrict,
  check ((coverage_term_id is null) = (amount_type is null)),
  check (from_at is null or until_at is null or from_at < until_at)
);

create index ix_run_check_scopes1 on adjudication.run_check_scopes (party_id, benefit_code);

create index ix_run_check_scopes2 on adjudication.run_check_scopes (coverage_term_id, amount_type);

create index ix_run_check_scopes3 on adjudication.run_check_scopes (account_ref);

create table adjudication.run_benefit_sources (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  source_decision_id uuid not null,
  item_no integer check (item_no > 0),
  excluded_reason text check (btrim(excluded_reason) <> ''),
  primary key (run_id, input_code, scope_no, source_decision_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (source_decision_id) references adjudication.decision_seals (decision_id) on delete restrict,
  check ((item_no is null) <> (excluded_reason is null))
);

create unique index ix_run_benefit_sources_use on adjudication.run_benefit_sources (run_id, input_code, source_decision_id) where item_no is not null;

create index ix_run_benefit_sources_origin on adjudication.run_benefit_sources (source_decision_id, run_id);

create table adjudication.run_covered_items (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  source_decision_id uuid not null,
  covered_no integer not null check (covered_no > 0),
  item_no integer check (item_no > 0),
  excluded_reason text check (btrim(excluded_reason) <> ''),
  primary key (run_id, input_code, scope_no, source_decision_id, covered_no),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (source_decision_id) references adjudication.decision_seals (decision_id) on delete restrict,
  foreign key (source_decision_id, covered_no) references adjudication.decision_covered_items (decision_id, covered_no) on delete restrict,
  check ((item_no is null) <> (excluded_reason is null))
);

create unique index ix_run_covered_items_use on adjudication.run_covered_items (run_id, input_code, source_decision_id, covered_no) where item_no is not null;

create index ix_run_covered_items_origin on adjudication.run_covered_items (source_decision_id, covered_no, run_id);

create table adjudication.run_received_amounts (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  receipt_version_id uuid not null,
  item_no integer check (item_no > 0),
  excluded_reason text check (btrim(excluded_reason) <> ''),
  primary key (run_id, input_code, scope_no, receipt_version_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (receipt_version_id) references payment.receipt_versions (receipt_version_id) on delete restrict,
  check ((item_no is null) <> (excluded_reason is null))
);

create unique index ix_run_received_amounts_use on adjudication.run_received_amounts (run_id, input_code, receipt_version_id) where item_no is not null;

create index ix_run_received_amounts_origin on adjudication.run_received_amounts (receipt_version_id, run_id);

create table adjudication.run_other_coverages (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  other_id uuid not null,
  item_no integer check (item_no > 0),
  excluded_reason text check (btrim(excluded_reason) <> ''),
  primary key (run_id, input_code, scope_no, other_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (other_id) references adjudication.other_coverage_versions (other_id) on delete restrict,
  check ((item_no is null) <> (excluded_reason is null))
);

create unique index ix_run_other_coverages_use on adjudication.run_other_coverages (run_id, input_code, other_id) where item_no is not null;

create index ix_run_other_coverages_origin on adjudication.run_other_coverages (other_id, run_id);

create table adjudication.run_amount_movements (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  movement_id uuid not null,
  item_no integer check (item_no > 0),
  excluded_reason text check (btrim(excluded_reason) <> ''),
  primary key (run_id, input_code, scope_no, movement_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (movement_id) references adjudication.coverage_amount_movements (movement_id) on delete restrict,
  check ((item_no is null) <> (excluded_reason is null))
);

create unique index ix_run_amount_movements_use on adjudication.run_amount_movements (run_id, input_code, movement_id) where item_no is not null;

create index ix_run_amount_movements_origin on adjudication.run_amount_movements (movement_id, run_id);

create table adjudication.run_scope_facts (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  change_id uuid not null,
  item_no integer check (item_no > 0),
  excluded_reason text check (btrim(excluded_reason) <> ''),
  primary key (run_id, input_code, scope_no, change_id),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (change_id) references claim.fact_changes (change_id) on delete restrict,
  check ((item_no is null) <> (excluded_reason is null))
);

create unique index ix_run_scope_facts_use on adjudication.run_scope_facts (run_id, input_code, change_id) where item_no is not null;

create index ix_run_scope_facts_origin on adjudication.run_scope_facts (change_id, run_id);

create table adjudication.run_hold_inputs (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  hold_id uuid not null,
  recorded_at timestamptz not null check (isfinite(recorded_at)),
  item_no integer check (item_no > 0),
  excluded_reason text check (btrim(excluded_reason) <> ''),
  primary key (run_id, input_code, scope_no, hold_id, recorded_at),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (hold_id, recorded_at) references adjudication.limit_hold_events (hold_id, recorded_at) on delete restrict,
  check ((item_no is null) <> (excluded_reason is null))
);

create unique index ix_run_hold_inputs_use on adjudication.run_hold_inputs (run_id, input_code, hold_id, recorded_at) where item_no is not null;

create index ix_run_hold_inputs_origin on adjudication.run_hold_inputs (hold_id, recorded_at, run_id);

create table adjudication.run_posting_inputs (
  run_id uuid not null,
  input_code text not null check (btrim(input_code) <> ''),
  scope_no integer not null check (scope_no > 0),
  decision_id uuid not null,
  account_ref text not null check (btrim(account_ref) <> ''),
  item_no integer check (item_no > 0),
  excluded_reason text check (btrim(excluded_reason) <> ''),
  primary key (run_id, input_code, scope_no, decision_id, account_ref),
  foreign key (run_id, input_code, scope_no) references adjudication.run_check_scopes (run_id, input_code, scope_no) on delete restrict,
  foreign key (run_id, input_code, item_no) references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
  foreign key (decision_id, account_ref) references adjudication.limit_movements (decision_id, account_ref) on delete restrict,
  check ((item_no is null) <> (excluded_reason is null))
);

create unique index ix_run_posting_inputs_use on adjudication.run_posting_inputs (run_id, input_code, decision_id, account_ref) where item_no is not null;

create index ix_run_posting_inputs_origin on adjudication.run_posting_inputs (decision_id, account_ref, run_id);

alter table payment.payouts add column recorded_at timestamptz not null default clock_timestamp() check (isfinite(recorded_at));

alter table payment.payment_returns add column recorded_at timestamptz not null default clock_timestamp() check (isfinite(recorded_at));

alter table payment.payout_reversals add column recorded_at timestamptz not null default clock_timestamp() check (isfinite(recorded_at));

create table settlement.interest_archives (
  calculation_id uuid not null,
  rule_version_id uuid not null,
  knowledge_at timestamptz not null check (isfinite(knowledge_at)),
  engine_hash text not null check (btrim(engine_hash) <> ''),
  input_hash text not null check (btrim(input_hash) <> ''),
  output_hash text not null check (btrim(output_hash) <> ''),
  primary key (calculation_id),
  foreign key (calculation_id) references settlement.late_interest_calculations (calculation_id) on delete restrict,
  foreign key (rule_version_id) references product.calculation_rule_versions (rule_version_id) on delete restrict,
  check (engine_hash ~ '^[0-9a-f]{64}$'),
  check (input_hash ~ '^[0-9a-f]{64}$'),
  check (output_hash ~ '^[0-9a-f]{64}$')
);

create table settlement.interest_payment_sources (
  calculation_id uuid not null,
  payment_ref text not null check (btrim(payment_ref) <> ''),
  primary key (calculation_id, payment_ref),
  foreign key (calculation_id) references settlement.interest_archives (calculation_id) on delete restrict,
  foreign key (payment_ref) references payment.payouts (payment_ref) on delete restrict
);

create table settlement.interest_return_sources (
  calculation_id uuid not null,
  return_id uuid not null,
  primary key (calculation_id, return_id),
  foreign key (calculation_id) references settlement.interest_archives (calculation_id) on delete restrict,
  foreign key (return_id) references payment.payment_returns (return_id) on delete restrict
);

create view adjudication.v_role_candidates with (security_invoker=true) as
select c.run_id, c.input_code, c.scope_no, c.item_no, 'DECISION'::text as source_kind
from adjudication.run_benefit_sources c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'COVERED'::text as source_kind
from adjudication.run_covered_items c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, p.receipt_kind as source_kind
from adjudication.run_received_amounts c join payment.receipt_versions p using (receipt_version_id)
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'OTHER'::text as source_kind
from adjudication.run_other_coverages c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'AMOUNT'::text as source_kind
from adjudication.run_amount_movements c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'FACT'::text as source_kind
from adjudication.run_scope_facts c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'HOLD'::text as source_kind
from adjudication.run_hold_inputs c
union all
select c.run_id, c.input_code, c.scope_no, c.item_no, 'POSTING'::text as source_kind
from adjudication.run_posting_inputs c;

create view adjudication.run_benefit_checks with (security_invoker=true) as
select s.run_id,s.input_code,s.scope_no,
 case when count(c.item_no)>0 then 'USED'
      when count(c.source_kind)>0 then 'EXCLUDED' else 'ABSENT' end as status_code
from adjudication.run_check_scopes s
left join adjudication.v_role_candidates c using(run_id,input_code,scope_no)
group by s.run_id,s.input_code,s.scope_no;

create view adjudication.v_input_violations with (security_invoker=true) as
with needed as (
 select r.run_id,d.input_code,d.source_kind,d.value_kind,d.allow_empty
 from adjudication.claim_calculations r
 join product.rule_benefit_inputs d using(rule_version_id)
), checked as (
 select run_id,input_code,bool_or(status_code='USED') as adopted
 from adjudication.run_benefit_checks group by run_id,input_code
)
select run_id,input_code,'MISSING_OR_UNDECLARED'::text as issue
from needed n full join checked c using(run_id,input_code)
where n.source_kind is null or c.adopted is null or (not n.allow_empty and not c.adopted)
union all
select c.run_id,c.input_code,'WRONG_KIND'
from adjudication.v_role_candidates c join needed n using(run_id,input_code)
where c.source_kind<>n.source_kind
union all
select i.run_id,i.input_code,'ORPHAN_OR_WRONG_TYPE'
from adjudication.calculation_inputs i join needed n using(run_id,input_code)
where (i.number_value is not null)<>(n.value_kind='NUMBER') or not exists (
 select from adjudication.v_role_candidates c
 where (c.run_id,c.input_code,c.item_no)=(i.run_id,i.input_code,i.item_no))
union all
select s.run_id,s.input_code,'MISSING_SCOPE'
from adjudication.run_check_scopes s join needed n using(run_id,input_code)
where (n.source_kind='OTHER' and (s.party_id is null or s.benefit_code is null))
 or (n.source_kind='AMOUNT' and s.coverage_term_id is null)
 or (n.source_kind in ('HOLD','POSTING') and s.account_ref is null)
 or (n.source_kind in ('ADVANCE','RECEIPT') and (s.party_id is null or s.event_group_id is null));

create view adjudication.v_hold_conversion_errors with (security_invoker=true) as
with ordered as (
 select h.account_ref,e.*,
 lag(e.held_qty) over(partition by e.hold_id order by e.recorded_at) as prior_qty,
 lag(e.state_code) over(partition by e.hold_id order by e.recorded_at) as prior_state
 from adjudication.limit_hold_events e join adjudication.limit_holds h using(hold_id)
)
select x.account_ref,x.decision_id
from ordered x left join adjudication.limit_movements m using(account_ref,decision_id)
where x.state_code='POSTED'
group by x.account_ref,x.decision_id
having bool_or(x.prior_state is null or x.prior_state not in ('PENDING','RESERVED'))
 or count(m.delta_amount)=0 or sum(x.prior_qty)>max(m.delta_amount);

create view adjudication.v_selected_decisions with (security_invoker=true) as
select run_id,input_code,source_decision_id from adjudication.run_benefit_sources where item_no is not null
union
select run_id,input_code,source_decision_id from adjudication.run_covered_items where item_no is not null
union
select u.run_id,u.input_code,d.claim_decision_id
from adjudication.run_received_amounts u
join payment.receipt_payout_lines p using(receipt_version_id)
join entitlement.benefit_allocations a using(allocation_id)
join entitlement.benefit_installments i using(installment_id)
join entitlement.awarded_benefits b using(benefit_id)
join entitlement.allocation_decisions d using(allocation_decision_id)
where u.item_no is not null;

create view adjudication.v_decision_source_errors with (security_invoker=true) as
select x.run_id,x.input_code,x.source_decision_id
from adjudication.v_selected_decisions x
join adjudication.claim_calculations r on r.run_id=x.run_id
join claim.claim_review_units t on t.review_unit_id=r.review_unit_id
join adjudication.claim_decisions d on d.decision_id=x.source_decision_id
join adjudication.claim_calculations a on a.run_id=d.run_id
join claim.claim_review_units u on u.review_unit_id=a.review_unit_id
left join adjudication.decision_seals z on z.decision_id=d.decision_id
join claim.v_rule_subjects ts on ts.review_unit_id=t.review_unit_id
join claim.v_rule_subjects us on us.review_unit_id=u.review_unit_id
join policy.policy_coverages tc on tc.coverage_id=t.coverage_id
join policy.policy_coverages uc on uc.coverage_id=u.coverage_id
where z.sealed_at is null or z.sealed_at>r.knowledge_at
 or ts.subject_key<>us.subject_key or tc.policy_id<>uc.policy_id
 or not exists (
  select from policy.benefit_input_bindings b
  where (b.coverage_id,b.benefit_ref,b.rule_version_id,b.input_code) =
        (t.coverage_id,t.benefit_ref,r.rule_version_id,x.input_code)
    and (b.source_coverage_id,b.source_benefit_ref)=(u.coverage_id,u.benefit_ref))
 or (exists (select from product.rule_benefit_inputs k
  where k.rule_version_id=r.rule_version_id and k.input_code=x.input_code and k.source_kind in ('DECISION','COVERED'))
  and exists (select from adjudication.claim_decisions n
  join adjudication.decision_seals s using(decision_id)
  where n.prior_decision_id=d.decision_id and s.sealed_at<=r.knowledge_at));

create view adjudication.v_version_source_errors with (security_invoker=true) as
select c.run_id,c.input_code,c.scope_no
from adjudication.run_received_amounts c
join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id)
join payment.receipt_versions p using(receipt_version_id)
where c.item_no is not null and
 (p.recorded_at>r.knowledge_at or p.is_void or s.party_id is distinct from p.recipient_id
  or ((p.receipt_kind='RECEIPT') <> exists(
    select from payment.receipt_payout_lines l where l.receipt_version_id=p.receipt_version_id))
  or exists(select from payment.receipt_payout_lines l join payment.payouts y using(payment_ref)
    where l.receipt_version_id=p.receipt_version_id and y.recorded_at>r.knowledge_at)
  or p.received_at<s.from_at or p.received_at>=s.until_at
  or not exists (select from adjudication.benefit_event_incidents e
    join claim.incident_revisions i using(revision_id)
    where e.event_group_id=s.event_group_id and i.incident_id=p.incident_id)
  or exists (select from payment.receipt_versions n where n.transfer_ref=p.transfer_ref
    and n.recorded_at>p.recorded_at and n.recorded_at<=r.knowledge_at)
  or not exists (select from payment.receipt_evidence z where z.receipt_version_id=p.receipt_version_id)
  or exists (select from payment.receipt_evidence z join evidence.evidence_records e using(evidence_id)
    where z.receipt_version_id=p.receipt_version_id and e.received_at>r.knowledge_at))
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_other_coverages c
join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id)
join adjudication.other_coverage_versions v on v.other_id=c.other_id
join adjudication.other_insurance_coverages o on o.other_id=v.other_id
where c.item_no is not null and
 (v.is_void or o.recorded_at>r.knowledge_at or o.insured_id is distinct from s.party_id
  or v.benefit_code is distinct from s.benefit_code
  or exists (select from adjudication.other_coverage_versions n
    join adjudication.other_insurance_coverages x using(other_id)
    where n.series_ref=v.series_ref and n.version_no>v.version_no and x.recorded_at<=r.knowledge_at))
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_amount_movements c
join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id)
join adjudication.coverage_amount_movements m on m.movement_id=c.movement_id
where c.item_no is not null and (m.recorded_at>r.knowledge_at
 or (m.coverage_term_id,m.amount_type) is distinct from (s.coverage_term_id,s.amount_type)
 or m.effective_at<s.from_at or m.effective_at>=s.until_at)
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_scope_facts c join adjudication.claim_calculations r using(run_id)
join claim.fact_changes f using(change_id)
where c.item_no is not null and (f.recorded_at>r.knowledge_at or not exists
 (select from adjudication.run_fact_changes z where z.run_id=c.run_id and z.change_id=c.change_id))
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_hold_inputs c join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id) join adjudication.limit_holds h on h.hold_id=c.hold_id
where c.item_no is not null and (c.recorded_at>r.knowledge_at or h.account_ref is distinct from s.account_ref
 or exists (select from adjudication.limit_hold_events n where n.hold_id=c.hold_id
  and n.recorded_at>c.recorded_at and n.recorded_at<=r.knowledge_at))
union
select c.run_id,c.input_code,c.scope_no
from adjudication.run_posting_inputs c join adjudication.run_check_scopes s using(run_id,input_code,scope_no)
join adjudication.claim_calculations r using(run_id) left join adjudication.decision_seals z using(decision_id)
where c.item_no is not null and (s.account_ref is distinct from c.account_ref or z.sealed_at is null or z.sealed_at>r.knowledge_at);

create view settlement.v_interest_source_errors with (security_invoker=true) as
select a.calculation_id,'CLOCK_OR_RULE'::text as issue
from settlement.interest_archives a join settlement.late_interest_calculations c using(calculation_id)
join product.calculation_rule_versions b using(rule_version_id)
where a.knowledge_at>c.calculated_at or b.recorded_at>a.knowledge_at
 or not exists(select from product.rule_release_events e where e.rule_version_id=a.rule_version_id
  and e.event_kind='PUBLISH' and e.recorded_at<=a.knowledge_at)
 or exists(select from product.rule_release_events e where e.rule_version_id=a.rule_version_id
  and e.event_kind='WITHDRAW' and e.recorded_at<=a.knowledge_at)
union
select x.calculation_id,'PAYMENT_LINE'
from settlement.interest_payment_sources x join settlement.interest_archives a using(calculation_id)
join settlement.late_interest_calculations c using(calculation_id)
join payment.payouts p using(payment_ref)
where p.paid_on>c.until_on or p.recorded_at>a.knowledge_at or not exists(select from payment.payout_lines l
 where l.payment_ref=x.payment_ref and l.allocation_id=c.allocation_id)
union
select x.calculation_id,'RETURN_LINE'
from settlement.interest_return_sources x join settlement.interest_archives a using(calculation_id)
join settlement.late_interest_calculations c using(calculation_id)
join payment.payment_returns p using(return_id)
where p.returned_on>c.until_on or p.recorded_at>a.knowledge_at or not exists(select from payment.payment_return_lines l
 where l.return_id=x.return_id and l.allocation_id=c.allocation_id)
 or not exists(select from settlement.interest_payment_sources y
 where y.calculation_id=x.calculation_id and y.payment_ref=p.payment_ref)
union
select a.calculation_id,'MISSING_PAYMENT'
from settlement.interest_archives a join settlement.late_interest_calculations c using(calculation_id)
join payment.payout_lines l on l.allocation_id=c.allocation_id
join payment.payouts p on p.payment_ref=l.payment_ref
where p.recorded_at<=a.knowledge_at and p.paid_on<=c.until_on
 and not exists(select from settlement.interest_payment_sources x
  where x.calculation_id=a.calculation_id and x.payment_ref=p.payment_ref)
union
select a.calculation_id,'MISSING_RETURN'
from settlement.interest_archives a join settlement.late_interest_calculations c using(calculation_id)
join payment.payment_return_lines l on l.allocation_id=c.allocation_id
join payment.payment_returns p on p.return_id=l.return_id
where p.recorded_at<=a.knowledge_at and p.returned_on<=c.until_on
 and not exists(select from settlement.interest_return_sources x
  where x.calculation_id=a.calculation_id and x.return_id=p.return_id);

create view settlement.v_interest_rechecks with (security_invoker=true) as
with late(kind,source_ref,allocation_id,posted_on,known_at) as (
 select 'RETURN',p.return_id::text,l.allocation_id,p.returned_on,p.recorded_at
 from payment.payment_returns p join payment.payment_return_lines l using(return_id)
 union all
 select 'REVERSAL',p.reversal_ref,l.allocation_id,p.reversed_on,p.recorded_at
 from payment.payout_reversals p join payment.payout_lines l using(payment_ref)
 union all
 select 'PAYOUT',p.payment_ref,l.allocation_id,p.paid_on,p.recorded_at
 from payment.payouts p join payment.payout_lines l using(payment_ref)
)
select x.kind,x.source_ref,c.calculation_id,c.allocation_id
from late x join settlement.late_interest_calculations c using(allocation_id)
join settlement.interest_archives a using(calculation_id)
where x.known_at>a.knowledge_at and x.posted_on<=c.until_on;

create view claim.v_rule_scope_hits with (security_invoker=true) as
with other_history as (
 select n.other_id as event_id, o.insured_id, p.benefit_code, k.recorded_at
 from adjudication.other_coverage_versions n
 join adjudication.other_insurance_coverages k on k.other_id=n.other_id
 join adjudication.other_coverage_versions p on p.series_ref=n.series_ref and p.version_no<=n.version_no
 join adjudication.other_insurance_coverages o on o.other_id=p.other_id
), received_history as (
 select n.receipt_version_id as event_id, n.recorded_at, p.recipient_id, p.incident_id
 from payment.receipt_versions n join payment.receipt_versions p
 on p.transfer_ref=n.transfer_ref and p.recorded_at<=n.recorded_at
)
select 'OTHER_COVERAGE'::text as kind,h.event_id,s.run_id
from other_history h join adjudication.run_check_scopes s
 on s.party_id=h.insured_id and s.benefit_code=h.benefit_code
join adjudication.claim_calculations r using(run_id) where h.recorded_at>r.knowledge_at
union
select 'RECEIPT',h.event_id,s.run_id
from received_history h join adjudication.run_check_scopes s on s.party_id=h.recipient_id
join adjudication.claim_calculations r using(run_id)
join adjudication.benefit_event_incidents g on g.event_group_id=s.event_group_id
join claim.incident_revisions i on i.revision_id=g.revision_id and i.incident_id=h.incident_id
where h.recorded_at>r.knowledge_at
union
select 'AMOUNT',m.movement_id,s.run_id
from adjudication.coverage_amount_movements m join adjudication.run_check_scopes s using(coverage_term_id,amount_type)
join adjudication.claim_calculations r using(run_id)
where m.recorded_at>r.knowledge_at
union
select 'HOLD',e.hold_id,s.run_id
from adjudication.limit_hold_events e join adjudication.limit_holds h using(hold_id)
join adjudication.run_check_scopes s using(account_ref)
join adjudication.claim_calculations r using(run_id) where e.recorded_at>r.knowledge_at
union
select 'POSTING',m.decision_id,s.run_id
from adjudication.limit_movements m join adjudication.decision_seals z using(decision_id)
join adjudication.run_check_scopes s using(account_ref)
join adjudication.claim_calculations r using(run_id) where z.sealed_at>r.knowledge_at;

create view claim.v_binding_targets with (security_invoker=true) as
select distinct d.decision_id as event_id,b.coverage_id,b.benefit_ref,b.rule_version_id,b.input_code,t.review_unit_id
from adjudication.claim_decisions d join adjudication.decision_seals z using(decision_id)
join adjudication.claim_calculations r using(run_id) join claim.claim_review_units u using(review_unit_id)
join claim.v_rule_subjects us on us.review_unit_id=u.review_unit_id
join policy.benefit_input_bindings b on (u.coverage_id,u.benefit_ref)=(b.source_coverage_id,b.source_benefit_ref)
left join (claim.claim_review_units t join claim.v_rule_subjects ts on ts.review_unit_id=t.review_unit_id)
 on (t.coverage_id,t.benefit_ref)=(b.coverage_id,b.benefit_ref) and ts.subject_key=us.subject_key;

create view claim.v_rule_impacts with (security_invoker=true) as
with recursive edge(src,dst) as (
 select src,dst from claim.v_unit_edges23
 union
 select s.review_unit_id,t.review_unit_id from adjudication.v_selected_decisions x
 join adjudication.claim_decisions d on d.decision_id=x.source_decision_id
 join adjudication.claim_calculations s on s.run_id=d.run_id
 join adjudication.claim_calculations t on t.run_id=x.run_id
), seed(kind,event_id,unit_id) as (
 select kind,event_id,review_unit_id from claim.v_impacted_units23
 union
 select h.kind,h.event_id,r.review_unit_id from claim.v_rule_scope_hits h
 join adjudication.claim_calculations r using(run_id)
 union
 select 'DECISION',event_id,review_unit_id from claim.v_binding_targets where review_unit_id is not null
 union
 select 'CHANGE',f.change_id,r.review_unit_id from adjudication.decision_covered_items c
 join claim.v_change_paths22 p on p.ancestor=c.change_id
 join claim.fact_changes f on f.change_id=p.descendant
 join adjudication.claim_decisions d on d.decision_id=c.decision_id
 join adjudication.claim_calculations r on r.run_id=d.run_id
 where f.recorded_at>r.knowledge_at
), reached(kind,event_id,review_unit_id) as (
 select * from seed
 union
 select r.kind,r.event_id,e.dst from reached r join edge e on e.src=r.review_unit_id
)
select * from reached;

create view claim.v_rule_unrouted with (security_invoker=true) as
with events(kind,event_id) as (
 select 'RECEIPT'::text,receipt_version_id from payment.receipt_versions
 union all select 'OTHER_COVERAGE',other_id from adjudication.other_coverage_versions
 union all select 'AMOUNT',movement_id from adjudication.coverage_amount_movements
 union all select 'POSTING',decision_id from adjudication.limit_movements
 union all select 'HOLD',hold_id from adjudication.limit_hold_events
)
select distinct e.kind,e.event_id from events e where not exists
 (select from claim.v_rule_impacts i where (i.kind,i.event_id)=(e.kind,e.event_id));


-- BR-85. The publication boundary is the release event, including the interval
-- before the first calculation. Concurrent edits and releases must both use SSI.
create function product.freeze_package85() returns trigger
language plpgsql set search_path = pg_catalog as $$
begin
 if current_setting('transaction_isolation') <> 'serializable' then
   raise exception 'BR85: serializable rule write required';
 end if;
 if tg_table_name='rule_release_events' then return new; end if;
 if tg_table_name='criterion_outcomes' then
   if exists(select from product.benefit_criteria b join product.rule_release_events e using(rule_version_id)
             where b.criterion_ref=new.criterion_ref) then
     raise exception 'BR85: released criterion';
   end if;
 elsif exists(select from product.rule_release_events where rule_version_id=new.rule_version_id) then
   raise exception 'BR85: released product package';
 end if;
 return new;
end;
$$;

do $package$
declare rel regclass;
begin
 foreach rel in array array[
   'product.rule_release_events'::regclass,'product.benefit_rules'::regclass,
   'product.award_requirements'::regclass,'product.rule_benefit_inputs'::regclass,
   'product.benefit_criteria'::regclass,'product.criterion_outcomes'::regclass,
   'product.rule_modifiers'::regclass,'product.benefit_coordination_rules'::regclass,
   'product.required_reviews'::regclass,'product.rule_fact_inputs'::regclass,
   to_regclass('product.pc_rule_requirements'),to_regclass('liability.mortgage_rules')]
 loop
   if rel is not null then
     execute format('create trigger package85 before insert on %s for each row execute function product.freeze_package85()',rel);
   end if;
 end loop;
end;
$package$;

create function adjudication.guard_trace() returns trigger
language plpgsql set search_path = pg_catalog as $$
declare
 r adjudication.claim_calculations%rowtype;
begin
 if tg_op <> 'INSERT' then raise exception 'Append only: %',tg_table_name; end if;
 if tg_table_name='rule_release_events' then
   perform 1 from product.calculation_rule_versions where rule_version_id=new.rule_version_id for update;
   new.recorded_at:=claim.record_time79(new.recorded_at);
   if new.event_kind='PUBLISH' and (
     not exists(select 1 from product.calculation_rule_versions v
       where v.rule_version_id=new.rule_version_id and v.recorded_at<=new.recorded_at)
     or (exists(select 1 from product.benefit_rules b where b.rule_version_id=new.rule_version_id)
       and not exists(select 1 from product.award_requirements a where a.rule_version_id=new.rule_version_id)))
   then raise exception 'RULE75: register award requirements and rule version before release'; end if;
   if not exists(select from evidence.evidence_records e where e.evidence_id=new.evidence_id
     and e.received_at<=new.recorded_at)
    or (new.event_kind='WITHDRAW' and not exists(select from product.rule_release_events e
       where e.rule_version_id=new.rule_version_id and e.event_kind='PUBLISH' and e.recorded_at<new.recorded_at))
   then raise exception 'Invalid release evidence or sequence'; end if;
 elsif tg_table_name in ('rule_benefit_inputs','benefit_rules','award_requirements') then
   perform 1 from product.calculation_rule_versions where rule_version_id=new.rule_version_id for update;
   if exists(select from product.rule_release_events where rule_version_id=new.rule_version_id)
   then raise exception 'Published inputs are immutable'; end if;
 elsif tg_table_name in ('receipt_payout_lines','receipt_evidence') then
   perform 1 from payment.receipt_versions where receipt_version_id=new.receipt_version_id for update;
   if exists(select from adjudication.run_received_amounts m
     join adjudication.run_archives a using(run_id) where m.receipt_version_id=new.receipt_version_id)
    or (tg_table_name='receipt_payout_lines' and exists(select from payment.receipt_versions v
      where v.receipt_version_id=new.receipt_version_id and v.receipt_kind<>'RECEIPT'))
   then raise exception 'Frozen receipt or external advance'; end if;
 elsif tg_table_name='decision_covered_items' then
   select a.* into strict r from adjudication.claim_decisions d
    join adjudication.claim_calculations a using(run_id) where d.decision_id=new.decision_id for update of d;
   if exists(select from adjudication.decision_seals where decision_id=new.decision_id)
    or not exists(select from adjudication.run_fact_changes f where f.run_id=r.run_id and f.change_id=new.change_id)
    or not exists(select from adjudication.run_clauses c join policy.coverage_clauses b using(coverage_clause_id)
       where c.run_id=r.run_id and b.clause_version_id=new.clause_version_id)
   then raise exception 'Frozen or unrelated covered item'; end if;
 elsif tg_table_name='late_interest_decisions' then
   perform 1 from settlement.interest_archives where calculation_id=new.calculation_id for update;
   if not found or exists(select from settlement.v_interest_source_errors x where x.calculation_id=new.calculation_id)
   then raise exception 'Interest inputs not verified'; end if;
 elsif tg_table_name in ('interest_payment_sources','interest_return_sources') then
   perform 1 from settlement.interest_archives where calculation_id=new.calculation_id for update;
   if exists(select from settlement.late_interest_decisions where calculation_id=new.calculation_id)
   then raise exception 'Interest already decided'; end if;
 elsif tg_table_name='run_archives' then
   select * into r from adjudication.claim_calculations where run_id=new.run_id for update;
   if not found then raise exception 'RULE79: unknown calculation run %',new.run_id; end if;
   if not exists(select from product.calculation_rule_versions g where g.rule_version_id=r.rule_version_id
       and g.recorded_at<=r.knowledge_at and g.valid_from<=r.basis_on and (g.valid_until is null or r.basis_on<g.valid_until))
    or not exists(select from product.rule_release_events e where e.rule_version_id=r.rule_version_id
       and e.event_kind='PUBLISH' and e.recorded_at<=r.knowledge_at)
    or exists(select from product.rule_release_events e where e.rule_version_id=r.rule_version_id
       and e.event_kind='WITHDRAW' and e.recorded_at<=r.knowledge_at)
    or exists(select from adjudication.v_input_violations x where x.run_id=new.run_id)
    or exists(select from adjudication.v_decision_source_errors x where x.run_id=new.run_id)
    or exists(select from adjudication.v_version_source_errors x where x.run_id=new.run_id)
   then raise exception 'Invalid release or input archive'; end if;
 elsif tg_table_name like 'run_%' then
   perform 1 from adjudication.claim_calculations where run_id=new.run_id for update;
   if not found then raise exception 'RULE79: unknown calculation run %',new.run_id; end if;
   if exists(select from adjudication.run_archives where run_id=new.run_id)
   then raise exception 'Run already archived'; end if;
 end if;
 return new;
end;
$$;

create trigger trace_guard before insert on product.benefit_rules for each row execute function adjudication.guard_trace();
create trigger trace_guard before insert on product.award_requirements for each row execute function adjudication.guard_trace();
create trigger trace_guard before insert or update or delete on product.rule_release_events for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on product.rule_benefit_inputs for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on policy.benefit_input_bindings for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.decision_covered_items for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.other_coverage_versions for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on payment.receipt_versions for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on payment.receipt_payout_lines for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on payment.receipt_evidence for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_check_scopes for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_benefit_sources for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_covered_items for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_received_amounts for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_other_coverages for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_amount_movements for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_scope_facts for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_hold_inputs for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on adjudication.run_posting_inputs for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on settlement.interest_archives for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on settlement.interest_payment_sources for each row execute function adjudication.guard_trace();

create trigger trace_guard before insert or update or delete on settlement.interest_return_sources for each row execute function adjudication.guard_trace();

create trigger trace_gate before insert on adjudication.run_archives for each row execute function adjudication.guard_trace();

create trigger trace_gate before insert on settlement.late_interest_decisions for each row execute function adjudication.guard_trace();

create function adjudication.guard_hold_totals() returns trigger
language plpgsql set search_path = pg_catalog as $$
begin
 if exists(select from adjudication.limit_hold_events h
  where h.hold_id=new.hold_id and h.state_code in ('POSTED','RELEASED')
  and exists(select from adjudication.limit_hold_events n
    where n.hold_id=h.hold_id and n.recorded_at>h.recorded_at))
 then raise exception 'Hold already closed'; end if;
 if new.state_code='POSTED' and exists(
  select from adjudication.v_hold_conversion_errors e
  join adjudication.limit_holds h using(account_ref)
  where h.hold_id=new.hold_id and e.decision_id=new.decision_id)
 then raise exception 'Hold conversion exceeds posted amount or lacks prior hold'; end if;
 return null;
end;
$$;
create constraint trigger trace_holds after insert on adjudication.limit_hold_events
 deferrable initially deferred for each row execute function adjudication.guard_hold_totals();

create trigger deny_truncate before truncate on product.rule_release_events for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on product.rule_benefit_inputs for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on policy.benefit_input_bindings for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.decision_covered_items for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.other_coverage_versions for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on payment.receipt_versions for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on payment.receipt_payout_lines for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on payment.receipt_evidence for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_check_scopes for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_benefit_sources for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_covered_items for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_received_amounts for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_other_coverages for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_amount_movements for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_scope_facts for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_hold_inputs for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on adjudication.run_posting_inputs for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on settlement.interest_archives for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on settlement.interest_payment_sources for each statement execute function claim.deny_truncate80();
create trigger deny_truncate before truncate on settlement.interest_return_sources for each statement execute function claim.deny_truncate80();
```


<a id="checks"></a>
## 8　驗證範圍與重現

靜態拆讀兩版完整建表段。每版對照擴充 20 張表、56 組外鍵的參照表、完整鍵順序與型別。含標的對應檢視表，每版新增 14 個檢視表。解析共用段 84 個 SQL 陳述與其中 2 個 PL/pgSQL 函式體，另解析兩種標的對應。以 Mermaid 11 解析 9 張圖。

依明列候選鍵及相依假設，本地程式枚舉 7,124 個屬性子集求閉包，核對最小鍵及非主屬性相依。另以含部分相依與跨表推導的反例確認能檢出違例。這只驗證已列依賴。下方是獨立的鍵值對照及十六組手算判準，資料為測試向量。未啟動 PostgreSQL 或正式規則引擎，沒有驗證執行計畫、交易鎖、觸發器實際順序、錯誤攔截及原件可取回性。

<details>
<summary>展開可複核的 Python 靜態反驗，使用 pglast 8.9</summary>

```python
# 獨立手算判準及鍵值反例，不執行 SQL
from pathlib import Path
from pglast import parse_sql, parse_plpgsql, ast
doc=Path("claims_rule_engine_review.md").read_text()
ddl=doc.split("\x60\x60\x60sql\n")[-1].split("\x60\x60\x60")[0]
stmts=[q.stmt for q in parse_sql(ddl)]
keys={t.relation.relname:[tuple(k.sval for k in z.keys) for z in t.tableElts
      if isinstance(z,ast.Constraint) and z.keys] for t in stmts if isinstance(t,ast.CreateStmt)}
used={t.relation.relname:tuple(i.name for i in t.indexParams) for t in stmts
      if isinstance(t,ast.IndexStmt) and t.unique and t.whereClause}
assert len(parse_plpgsql(ddl))==2 and len(keys)==20 and len(used)==8
def collision(table,a,b):
    return any(all(a[x]==b[x] for x in k) for k in keys[table]+[used[table]])
p=dict(run_id='R',input_code='A',scope_no=1,item_no=1,source_decision_id='D',
       receipt_version_id='T1',covered_no=1)
assert collision('run_benefit_sources',p,dict(p,item_no=2,scope_no=2))
assert not collision('run_received_amounts',p,dict(p,item_no=2,receipt_version_id='T2'))
assert not collision('run_covered_items',p,dict(p,covered_no=2))
assert collision('run_covered_items',p,dict(p,item_no=3))
assert not collision('run_benefit_sources',p,dict(p,input_code='STATUS'))
# 01–04
assert [min(1500,5000*r*30//10000) for r in (82,58)]==[1230,870]
def asof(entries,cut):
    acc={}
    for known,ref,value in sorted(entries):
        if known<=cut: acc[ref]=value
    return acc
events=[(1,'T1',10),(2,'T2',20),(3,'T2',0)]
assert [100-sum(asof(events,k).values()) for k in (0,1,2,3,2)]==[100,90,70,90,70]
assert "k.source_kind in ('DECISION','COVERED')" in ddl
assert [amount for _,amount in [('D1',10)] if asof(events,3)['T1']==amount]==[10]
assert [max(40,b-a) for b,a in [(70,40),(80,30)]]==[40,50]
assert [(100-paid,paid) for paid in (30,0)]==[(70,30),(100,0)]
# 05–09
def share(b,late):
    a=min(60,80*60//(60+(0 if late else b)))
    return a,min(b,80-a)
assert [share(0,False),share(40,False),share(40,True)]==[(60,0),(48,32),(60,20)]
assert [(30+2)*130*(120 if m>24 else 100)//100 for m in (25,24,8)]==[4992,4160,4160]
assert [750000-paid-held for paid,held in ((730000,10000),(740000,0),(730000,0))]==[10000,10000,20000]
assert sum([5000,5000])>5000
assert "Hold already closed" in ddl
assert all(tag in ddl for tag in ('MISSING_PAYMENT','MISSING_RETURN'))
assert {'P','R'}-{'P'}=={'R'}
assert [min(80,60+sum(q for effective,known,q in [(d,2,40)] if effective<=5 and known<=k))
        for d,k in [(4,1),(4,2),(6,2)]]==[60,80,60]
assert [[n for n,a,d,k in [('P','A',1,1),('R','A',2,4),('X','B',2,3)]
        if a=='A' and d<=3 and k<=cut] for cut in (3,4,3)]==[['P'],['P','R'],['P']]
# 10–16
assert [0 if 'X' in scope else min(20000-15000,25000-15000)
        for scope in ({'X'},{'Y'})]==[0,5000]
assert [1000000*p//100 for p in (5,100,105)]==[50000,1000000,1050000]
assert [10<=14 and (not needs_same or same) for needs_same,same in [(False,False),(True,False),(True,True)]]==[True,False,True]
assert [n<6 and not (same_site and same_session and paid) for n,same_site,same_session,paid
        in [(5,1,1,0),(6,1,1,0),(5,1,1,1),(5,0,1,1)]]==[True,False,False,True]
assert [min(2800-max(1000,o),2000) for o in (1600,0)]==[1200,1800]
assert [sum(max(0,x*8//10-10) for x in ([100] if hours<72 else [60,40]))
        for hours in (71,73)]==[70,60]
assert min(100,85+min(30,20))==100
# 正反對照，範圍改人且原查無時取新舊聯集，循環只走一次
checks={'A':('P','FUNERAL'),'B':('Q','FUNERAL'),'C':('R','OTHER')}
hits={r for r,scope in checks.items() if scope in {('P','FUNERAL'),('Q','FUNERAL')}}
assert hits=={'A','B'}
edges={('A','X'),('X','Y'),('Y','X')}
while True:
    new=hits|{dst for src,dst in edges if src in hits}
    if new==hits: break
    hits=new
assert hits=={'A','B','X','Y'}
print('16 cases and key checks complete')

```

</details>
