# 理賠規則引擎 ERD｜七份條款、十六組靜態反驗

> **歷史反驗紀錄**　本文記錄修正前的五表草案。修正後請閱讀[規則引擎 ERD、DDL 及十六組驗收](./claims_rule_engine_review.md)。下方程式固定讀取原五表快照。

**結論　保留五表草案的決定依賴設計，暫緩認定它已涵蓋完整核賠來源。** 優先看第 10 案。全鑫附約要求辨認特定日期的門診手術有沒有依住院條款給付，只有住院總額無法回答。另有兩個更正風險。旅行業責任險在核定金額不變時，因請求權人實際受領不同而改變死亡給付。富邦人壽喪葬費用分攤在沒有任何新付款時，也能因多一筆投保而改變。只從核賠決定及他保付款向下追，兩種更正都可能漏掉。

受驗對象為原五表草案第 1、4–8 節（文末保留原 DDL），對照 [PR #28 通用版](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L1-L3) 與 [壽險精簡版](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L1-L3) v0.1.5。五表是尚未套用的提案。產險案例只驗通用版。未變更基線、執行資料庫、呼叫正式規則引擎或升版。

**取材與判準**　條款取自 [Arcpoise 固定提交的正規化文本](https://github.com/Xing00000/Arcpoise/tree/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources)。含富邦人壽三份商品條款、旅行業責任保險參考條款、商業火災保險基本條款及兩份附加條款。以下逐案連到原文行號。未核對簽發保單、批註或原始 PDF。未註明為附表數字的案情、時序與金額均為測試假設，金額同幣別，假定其他條件成立。「可表達」僅指有適當的資料關係，未驗證完整交易。

## 一　先用核定額相同的兩案測試

### 01　決定相依可以成立，但須釐清「所支付」

[富邦人壽綜合住院醫療保險附約第 12 條第 5 至 8 款](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L158) · [附表一](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L280-L290) · [附表二](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L306-L308)

一單位、合格實支 5,000 元、僅一項手術，未碰到住院總限額。先沿用草案第 8 節假設，以確認可給付的手術金作為療養金基礎。原文用「所支付」，簽發契約若要求實際付訖，還要通過第 02 案的金流檢查。

|時點|手術金與療養金|ERD 應留下的關係|
|---|---|---|
|原案|膽囊切除術 82%，手術金 4,100，療養金 1,230|療養理算 B1 的 `SURGERY_AWARD` 第 1 行指向已封存決定 D1，步驟採同一行計算 30%，另驗上限 1,500。|
|更正|更正為闌尾切除術 58%，手術金 2,900，療養金 870|由 D1 反查 B1。新理算 B2 引用 D2，差額 −360。原 B1 仍應重現 1,230。|
|錯接測試|換成另一位被保險人相同金額的封存決定 D9|三組來源外鍵仍可成立。封存服務須依對象、承保項目、事故及規則版退回。只比金額會漏。|

**判定　草案可表達決定依賴。** [舊通用版](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19259-L19312)及[壽險版](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L16952-L17005)的固定協調檢核仍待替換。草案第 6 節已列跨表驗證，外鍵測試不能證明該服務已實作。

### 02　失能後死亡，已受領金額才是差額基礎

[旅行業責任保險參考條款第 4、5 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L38-L47)規定同一事故、兩項申領條件均符合時，死亡金扣除請求權人「已受領失能保險金」。設死亡金 100、同一筆失能核定 D 為 30。假設下列受領均有有效證明，無其他扣減。

|死亡理算時已確認受領|死亡應給付|若逕扣 D 的核定額|
|---|---:|---:|
|確認尚未受領|100|少給 30|
|第一筆 10|90|少給 20|
|第一筆 10、第二筆 20|70|相同，但無法從 D 得知分筆來源|

**判定　超出 BR-05，逐筆來源無法由現有決定關係承載。** 以同一個理算 R、角色 RECEIVED、決定 D，分別寫第 1、2 行，主鍵不同，仍撞 `UNIQUE (run_id, input_code, source_decision_id)`。即使放寬唯一鍵，兩行也沒有受領事實鍵。用一行總額加外部憑據可以保存數值，無法單靠這條關係反查更正的是哪一筆。

**更正測試**　第二筆 20 的受領證明經更正，確認當時只有第一筆有效。D 維持 30。應從第二筆找回原死亡理算，原案重播 70，新理算 90，差額 +20。只監聽 D 的改版，這次沒有事件。尚未查明受領情形也不能直接當成已證明為零。

沿用[付款與分配行](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15960-L15996)、[退匯及退匯行](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17149-L17171)。若已證明付款行可代表受領，理算可直接綁該行及更正版本。若有不同受領人、部分受領或受領日不等於付款日，另存受領事實版本、當事人、金額、幣別、發生日、得知時間及證據，再分攤至原付款行。銀行退回是否影響受領，依證據及規則判斷。

### 03　失能合併的「視同已給付」可以從未有過理賠

[同條第 2 至 4 項](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L44-L46)。設先前失能從未申請，單獨本次可領 40。用假設的附表查值測分支，合併 70 減先前 40 得 30，應採單獨 40。若合併 80 減先前 30 得 50，則採 50。同手或同足須先依條款擇一。

**判定　可由醫療事實、認定及計算步驟支援。** 先前失能的擬制額來自可追溯的狀態與附表。不可為此虛建舊核賠或付款。沿用[認定角色](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15029-L15039)要注意[同審理單元、同認定案件及時間限制](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L18061-L18080)。若舊傷在另一案件，取其證據在本案作有依據的評定。若本次才同時查明兩種狀態，可在本案分別建立判準認定，不得倒填評定時間來通過 PRIOR 限制。

### 04　旅行業者已先賠，給付對象也跟著變

[同參考條款第 18 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L128-L130)。假設應負責金額及限額都是 100，被保險人已先賠請求權人 30。一般情形下請求權人餘額上限 70，被保險人可受償 30。有不得扣除約定時，請求權人上限回到 100，被保險人不再依第二項受償。

**判定　缺少可直接追溯的外部先賠來源。** [他保付款](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L14892-L14920)要求他保契約，旅行業者自行賠付無此前提。先賠行、付款方、收款方及例外約定需能獨立更正，並連到本次採用的憑據。引擎判定責任及上限，權利分配層核對兩個受款方，付款層執行匯款。只驗總額 100 會漏掉分錯人的情形。

## 二　原先沒採用的資料，更正後找得到誰

### 05　喪葬費用分攤，新增他保契約但還沒有付款

[富邦人壽憶心相守終身健康保險第 16 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L225-L238)。限定符合條文所列受監護宣告及投保日期條件的案件。以 100 模擬法定上限，先順位應理賠 20，其後不同公司的 A、B 要保時間相同或無法區分，保額分別 60、40。以下只算可負擔金額，退還超額部分所繳保費另計。

|得知時間|當時掌握的契約|A 的結果|應能追到的對象|
|---|---|---:|---|
|K1|先順位及 A|60|原理算 A1、已查詢的被保險人及保障範圍。|
|K2|補登原已存在的 B，未付款|48|A1 應重審。餘額 80 按 60 比 40 分攤，B 為 32。重播 A1 仍為 60。|
|K3|更正要保書，確知 B 晚於 A|60|反查採用舊 B 的 A2。A 先取 60，B 只剩 20。不得將兩版 B 各納入一次。|

**判定　能記錄分攤，無法據此保證找全更正影響。** [他保承保資料](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L14872-L14890)有投保時間和保額，[分攤表](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15212-L15225)有順位及金額。不同 `other_id` 未明示哪筆修正哪筆，也缺少可直接限定同一類喪葬保障的給付鍵。[既有查核](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19549-L19561)核對記錄時間，未證明已收齊同一順位契約。A1 從未看過 B，從舊的採用關係回查 B 找不到 A1。

[事實種類](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L20311-L20329)未列他保承保資料。[通用版追查](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21393-L21407)及[兩版待查事件清單](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21436-L21456)（[壽險對照](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L18631-L18648)）的 OTHER 使用付款鍵。單獨新增 B，沒有 `payment_id`。若另有掛到案件的憑據，其他路徑仍可能命中。不能依賴附帶事件保證查全。

**最低修正**　用穩定他保投保項目鍵串接歷次資料。依原、新被保險人及保障範圍的聯集重查，保留同順位候選、排除理由與當時可見版本。即使 B 原先不存在，也能從 A1 的查詢範圍找到它。無權讀取他公司資料時保留待查，不能假設金額為零。

### 06　健康增值，前一次事故沒有申請過

[富邦綜合住院第 13、14 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L166-L180)及[附表一](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L295-L298)。社會保險型一單位、住院 31 日，選日額補償，日額 130，前 30 日加超過的 1 日加倍，合計 4,160。同事故不得兼領第 12 條。持續有效超過 24 個月後首次事故符合增值條件時，另加 832，合計 4,992。剛好 24 個月且無其他適用事由，仍為 4,160。

後來補到 8 個月前另一次事故出院紀錄，當時未申請給付。首次事故及上次出院間隔兩條件都失效，應重算為 4,160。另有曾申請情形時還要檢查重新起算。

**判定　可先沿用事實歷程，需能驗明所查區間。** [既有被保險人及就醫回查](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21308-L21335)能擴大候選。草案的 `ABSENT` 只表示某角色查無決定，不能推論沒有前次就醫。同一次查詢可能採用當次住院，同時排除其他住院。[事實核對](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L20908-L20929)按實體類別彙總，草案按角色彙總。兩者都需可取回的範圍與候選清單才能說明每一筆取捨。

### 07　年度總限額，尚未申請仍占用

[富邦人壽全鑫一年期住院醫療健康保險附約第 12 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L220-L227)與[計劃 1 附表](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L389-L402)。年度限額 750,000，已給付 730,000，另有已確定應給付但未申請 10,000，餘額只有 10,000。若該權利轉成正式過帳，餘額維持 10,000。若證明自始無該權利，重算餘額為 20,000。

**判定　核心已有占額事件，尚需核對轉帳數量。** [占額與過帳](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15499-L15526)能表示尚無決定的權利。[check_holds13](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19426-L19452)檢查同帳戶、同決定存在正過帳。將兩筆各 5,000 的占額同指一筆 5,000 過帳，存在性檢查本身不能排除重複轉銷。需核對每筆轉入數及合計守恆，並封存當時的占額成員。引擎判斷哪些權利應占用。

### 08　商火復額，原賠案決定完全沒變

[商業火災保險基本條款第 31 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E5%9F%BA%E6%9C%AC%E6%A2%9D%E6%AC%BE.txt#L257-L265)。保額 100，第一次已賠 40，第二次可認列損失 80。未復額時至多 60。若事後證明第二次事故前已完成修復、加繳保費並生效復額 40，則可到 80。若復額在第二次事故後才生效，仍為 60。

**判定　異動可存，追查缺直接入口。** [保額異動](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15527-L15542)已有 `effective_at` 和 `recorded_at`，復額可無核賠決定。[餘額檢查](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19610-L19630)不能替代「哪些理算用過這個餘額」。應以投保條件、保額種類、適用時點及已知截止點定位候選，從復額、沖回及調整各自發動。第 05 案所列兩版事件清單也未列 `movement_id`。無須把同給付前後兩次事故建成循環依賴。

### 09　遲延利息，退匯發生日與得知日不同

[富邦綜合住院第 11 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L110-L115)。收齊文件後 15 日及可歸責條件均須判定。假設兩給付分別在不同日期備齊，分別算期限。某筆原以為已付清，K1 已結算，K2 才接到銀行通知，其退匯發生日早於 K1。重播 K1 不能自動看見晚到退匯，K2 再依歸責及停息條件重審對應本金區段。條文未直接規定每種退匯的歸責。

**判定　原始給付的規則封存不足以涵蓋後續計息。** [給付期限對應](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L13855-L13863)、[期限](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L14316-L14331)、[逐分配計息](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15785-L15821)及[分段檢核](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17929-L17964)已存在。[退匯投影](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17149-L17190)有退匯日，未提供該事件登錄時刻。利息理算需能連到計息規則版本、得知截止點與採用的付款、退匯行。利率、歸責及日數算法放規則包。

## 三　核賠決定本身是否夠細

### 10　同額住院理賠，門診手術可能一案給付、一案不給付

**這是五表草案在決定依賴範圍內最值得優先補的反例。** [全鑫第 8 條第 3 項第 8、9 款](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L137-L147)包含符合條件的急診及住院前後門診費用。[第 9 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L171-L183)另明定，若「該日門診手術」已依上述兩款給付，不再給付該日門診手術醫療費用保險金。

設兩案都有一筆已封存、已給付的住院金 10,000。同一被保險人住院前第 3 日有門診手術 X，健保身分、合格實支 20,000、沒有他保，符合其他資格，無次數或年度限額問題。[第 9 條費用算法](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L156)及[計劃 1 附表](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L389-L399)給出的獨立計算值為 `min(20,000 − 15,000, 25,000 − 15,000) = 5,000`。

|差異|第 8 條已給付範圍|第 9 條結果|
|---|---|---:|
|甲|已按第 9 款給付當日手術 X|0|
|乙|給付其他符合條件的費用，未給付當日手術 X|5,000|

`run_benefit_sources` 能定位來源決定，由此也能找到[來源理算及金額](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15346-L15363)、[費用認列](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15145-L15156)與[計算行](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15118-L15128)。但認列費用、扣除自負額後實際涵蓋的費用、人工改判後的核給範圍可能不同。來源決定存在或金額正值，皆不足以證明「已依該款給付當日手術」。`CODE` 可保存已判好的答案，仍要能從答案找回判定依據。

**最小修正**　若每個來源審理單元已能唯一對應給付範圍，直接沿用。若住院一筆決定包多日，補「封存決定涵蓋明細」到給付依據、實際處置或費用版本的關聯。下游輸入只連到實際採用的涵蓋明細。跨日查核時保留被排除的候選與原因。不能把計算前的可認列額自動當成給付額，也不需要硬訂每一款的金額分攤公式。

**驗收**　把原先涵蓋 X 更正為只涵蓋另一日的 Y，維持住院總額不變。原第 9 條判斷重播仍為 0。重審 X 得 5,000，Y 同日若另有申請也列候選。同一批費用若同時送審，先確認第 8 條承擔範圍，未定前保留待判，不能讓兩項互相等待已封存決定。

## 四　對照組與條款邊界

|案號與原文|反驗結果|資料庫及引擎分工|
|---|---|---|
|11　[憶心相守第 2 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L49-L64)、[第 14、15 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L205-L223)|保額固定 100 萬。第 2 保單年度首次符合輕度條件，領 5 萬且限一次。其後符合中重度，連續 90 日、屆滿仍生存，屆滿時已過繳費期間且為第 2 年度以後，給付 105 萬。若仍在繳費期內則 100 萬。條文未要求再扣輕度的 5 萬。|[基準日與條款](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L14933-L14979)、[資格期間](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L14818-L14831)、[理算採用範圍](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15049-L15083)可區分診斷日、屆滿日及用額時點。連續性、中斷及資格由引擎判斷。第 15 條給付後的契約終止要另驗[效力異動](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15544-L15554)，不能只改疾病事實。|
|12　[綜合住院同一次事故](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L38-L39)與[全鑫第 11 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L215-L219)|同病、出院後第 10 天轉到另一家醫院住院。前者合併，後者欠缺同院條件。改為同院則兩者皆合併。|沿用[依條款版建立的事故群組及成員](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L14778-L14816)。同一對就醫事實可有不同分組。若一理算有多群組，查核要能指明採哪一組。|
|13　[全鑫第 9、10 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L181-L183)及[相互限制](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L213-L214)|同場同部位門診手術及特定處置只給一項。不同部位時該互斥條件不成立，仍要各驗資格。門診手術同年度已有 5 次可驗第 6 次，已有 6 次不能再給第 7 次。|[場次與部位](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21179-L21195)、[額度帳戶](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15171-L15197)可沿用。條文未決定一律給較高者或由申請人選擇。有實際選擇權才記[選擇紀錄](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L14835-L14869)。過去次數用帳戶歷史，保留禁止同項自我依賴的檢查。|
|14　[全鑫第 7 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L94-L101)、[附表](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L389-L392)及[第 12 條排除](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L220-L225)|健保身分、一天合格房費 2,800，符合原收據扣抵的他保給付 1,600，自負額 1,000，限額 3,000。按第 7 條取較大者，結果為 1,200。若該筆改認不屬應扣他保，則為 1,800。相同已付部分不能重扣。|使用[他保付款與收據行](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21196-L21210)及原件佐證。引擎判斷應否列入、取大及上限。無須設置商品專用的取大欄。|
|15　[商火地震附加條款第 2 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%9C%B0%E9%9C%87%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L8-L16)|兩次地震損失 60、40，適用比例 80%，每事故自負額 10。相隔 71 小時，合併後得 70。若更正為 73 小時，分開得 38 加 22，共 60。|先依條款分組再按比例，最後扣自負額。[步驟與運算元](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15227-L15254)可表達。更正時重建兩邊的群組成員，舊群組保留。|
|16　[商火租金損失附加條款第 5 至 7 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E7%A7%9F%E9%87%91%E6%90%8D%E5%A4%B1%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE(%E5%95%86%E6%A5%AD%E9%81%A9%E7%94%A8).txt#L28-L43)|已處理自負日數及月限額的租金損失 85，必要合理復原費 30，減少損失 20。費用先受限為 20，合計 105 再受保額 100 限制。|費用及減少的損失分別存證，規則計算兩道上限。若拆成兩個獨立審理單元，要共用額度並驗總額。條文未指定先削減哪項，不能直接認定必分為 85、15。|

## 五　ERD 修正優先順序

下列為邏輯關係建議。先驗既有實體是否已能唯一定位，再決定是否實體化。各來源沿用其真正的外鍵，避免用一個文字欄同時指向核賠、費用與銀行紀錄。

|優先|最小關係與候選鍵|為何必要|
|---|---|---|
|1　核給範圍|`decision_covered_items` 核給涵蓋明細，以 `(decision_id, covered_no)` 識別。由明細連到適用款次及處置或費用版本。`run_covered_items` 理算採用明細，以運算輸入鍵加來源明細鍵去重。|第 10 案。一筆決定可涵蓋多筆事實。若多行共同構成一個輸入，容許多對多。核賠後改判須採最終涵蓋範圍。|
|2　受領及先賠|`run_received_amounts` 理算採用受領明細，以運算輸入鍵加受領版本鍵去重。內部受領連至付款分配行，外部先賠連到有當事人的外部履行事實。|第 02、04、09 案。不得為每期付款另造角色。擬制額留在認定與步驟。內、外部來源分別核對證據、幣別、時點及沖回。|
|3　查詢範圍與候選|`run_benefit_checks` 保留每角色一列。角色需查多組時，`run_check_scopes` 查核範圍以 `(run_id, input_code, scope_no)` 識別，分別引用事故群組、他保投保範圍或額度帳戶。候選以範圍鍵加具體版本鍵去重。|第 05–08、12 案。能分開「未查」、「查無」、「排除」、「採用」。若原件清單已可驗證且有反查索引，無須把同一清單全量複製成表。就醫事實仍走事實查核。|
|4　更正與重播|把他保投保版本、受領版本、保額異動及利息來源加入異動入口。查詢舊、新範圍聯集，沿[既有影響圖](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21284-L21303)及新採用關係往下查，再用[候選單元](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21421-L21435)涵蓋尚未理算者。|確定採用與可能受影響分開輸出。以事件版本與審理單元去重。無法定位的事件進待查清單。候選命中不等於自動改判或追回款項。|

**封存規則**　運算輸入鍵沿用 `(run_id, input_code, item_no)`。原決定角色仍遵守 BR-04 的唯一性。同一輸入不得藉不同來源關係把一筆金額算兩次。角色須對應所選規則版本，候選須驗證對象、期間及給付範圍。同一角色有一筆採用及一筆排除時，表頭摘要可為 USED，排除者保留在明細或可驗證的清單中。空集合也要留查詢範圍。

**驗收門檻**　每案封存規則包與外部表版、引擎、輸入和輸出原件及摘要。先按原 `run_id` 重播，再依新得知時間另開理算。原件缺失應回報無法重現。優先驗第 10 案總額不變、第 02 案決定不變、第 05 案沒有付款、第 08 案只有復額。這四案都要能列出原審理單元、重審候選、採用版本與差額，另以無關被保險人或無關標的作負對照。

## 六　可重做的靜態檢查

用 `pglast 8.9` 解析草案 5 張表、11 組外鍵，取出主鍵、唯一鍵和來源外鍵。以符號代替 UUID 比對鍵值，並檢查兩版的事實清單及待查事件。下列斷言已執行通過，代表成功重現所述限制。未執行整個交易、觸發器或規則引擎，算例只是獨立推導的預期值。

|檢查|觀察|
|---|---|
|同角色、同決定、不同輸入行|撞唯一鍵。不同決定可分行，同一決定也可分別用作金額與狀態。|
|同次、同角色分記採用及排除|撞查核主鍵。表頭只能作摘要。|
|已封存 D9 與未封存 D0|就來源表的三個外鍵，D9 可連、D0 不可連。須另驗 D9 的業務歸屬。|
|同保障同給付的前次資料|依賴表的自我參照檢查沒有期間維度。前次次數與餘額優先走帳戶歷史。|
|他保投保、承保金額異動|兩版的指定列舉未直接包含兩種來源。此檢查不排除同時新增另一事件而間接命中。|

<details>
<summary>展開 Python 靜態檢查碼，從本文及兩份基線所在目錄讀取</summary>

```python
from pathlib import Path
from pglast import ast, parse_sql
from pglast.stream import RawStream
from hashlib import sha256
doc = Path("claims_rule_engine_clause_audit.md").read_text()
ddl = doc.split("\x60\x60\x60sql\n")[-1].split("\x60\x60\x60")[0]
assert sha256(ddl.encode()).hexdigest() == "bd560f8c136c0fa5f1be1604ad9c0ac1fb3c6f43ed6bf2c531da2c7f25d4c969"
tabs = {s.stmt.relation.relname:s.stmt.tableElts for s in parse_sql(ddl)
        if isinstance(s.stmt,ast.CreateStmt)}
def fields(nodes):
    return tuple(n.sval for n in nodes)
def rules(t):
    return [c for c in tabs[t] if isinstance(c,ast.Constraint)]
def collisions(t, a, b):
    return [fields(c.keys) for c in rules(t) if c.keys
            and all(a[k]==b[k] for k in fields(c.keys))]
src, chk, dep = "run_benefit_sources", "run_benefit_checks", "benefit_dependencies"
fk = [(fields(c.fk_attrs),c.pktable.relname,fields(c.pk_attrs))
      for c in rules(src) if c.pktable]
assert len(tabs)==5 and sum(bool(c.pktable) for t in tabs for c in rules(t))==11
a = dict(run_id="R", input_code="AMOUNT", item_no=1, source_decision_id="D")
assert collisions(src,a,dict(a,item_no=2)) == [("run_id","input_code","source_decision_id")]
assert not collisions(src,a,dict(a,item_no=2,source_decision_id="D2"))
assert not collisions(src,a,dict(a,input_code="RESULT"))
assert collisions(chk,dict(a,status_code="USED"),dict(a,status_code="EXCLUDED")) == [("run_id","input_code")]
# A sealed but unrelated D9 satisfies the three source FKs in isolation.
parents = {"run_benefit_checks":{("R","AMOUNT")},
           "calculation_inputs":{("R","AMOUNT",1)}, "decision_seals":{("D",),("D9",)}}
def linked(row):
    return all(tuple(row[k] for k in cols) in parents[t] for cols,t,_ in fk)
assert len(fk)==3 and linked(a) and linked(dict(a,source_decision_id="D9"))
assert not linked(dict(a,source_decision_id="D0"))
print("5 DDL tables, 11 FKs. Source FKs:",fk)
print("Dependency CHECK:",[RawStream()(c.raw_expr) for c in rules(dep) if c.raw_expr])
def section(begin, end):
    return u.split(begin,1)[1].split(end,1)[0]
for base in ("insurance_claims","life_claims_simple"):
    u = Path(base+"_v0_1_5.md").read_text()
    change = section("create table claim.fact_changes (","\n);")
    route = section("create view claim.v_unrouted23 ","select e.* from events e")
    assert "entity_name in" in change and "other_insurance_payments" in route
    for obj in ("other_insurance_coverages","coverage_amount_movements"):
        assert obj not in change + route
    assert "payment_returns" in route
    print(base,"route scan complete")
# The following are independent expected values. No rule engine is invoked.
assert min(20000-15000,25000-15000) == 5000
assert [100-sum(x) for x in ([],[10],[10,20])] == [100,90,70]
assert [max(40,b-p) for b,p in [(70,40),(80,30)]] == [40,50]
assert [min(1500,min(5000,5000*r//100)*30//100) for r in (82,58)] == [1230,870]
assert min(2800-max(1000,1600),3000-1000) == 1200
assert (30+2)*130*120//100 == 4992
assert [750000-730000-x for x in (0,10000)] == [20000,10000]
assert [min(60,80*60//(60+b)) for b in (0,40)] == [60,48]
assert 80*40//100 == 32 and 1000000*105//100 == 1050000
assert [min(80,100-40+r) for r in (0,40)] == [60,80]
assert [sum(max(0,n*8//10-10) for n in xs) for xs in ([100],[60,40])] == [70,60]
assert min(100,85+min(30,20)) == 100
print("Expected values verified")
```

</details>


<details>
<summary>受驗的歷史 DDL 快照（僅供重做原反驗，不得與修正版併用）</summary>

```sql
create table product.rule_release_events (
    rule_version_id uuid not null,
    event_kind text not null check (event_kind in ('PUBLISH','WITHDRAW')),
    recorded_at timestamptz not null default clock_timestamp() check (isfinite(recorded_at)),
    actor_ref text not null check (btrim(actor_ref) <> ''),
    evidence_id uuid not null,
    primary key (rule_version_id, event_kind),
    unique (rule_version_id, recorded_at),
    foreign key (rule_version_id) references product.calculation_rule_versions (rule_version_id) on delete restrict,
    foreign key (evidence_id) references evidence.evidence_records (evidence_id) on delete restrict
);

create table product.rule_benefit_inputs (
    rule_version_id uuid not null,
    input_code text not null check (btrim(input_code) <> ''),
    value_kind text not null check (value_kind in ('NUMBER','CODE')),
    allow_empty boolean not null,
    primary key (rule_version_id, input_code),
    foreign key (rule_version_id) references product.benefit_rules (rule_version_id) on delete restrict
);

create table policy.benefit_dependencies (
    coverage_id uuid not null,
    benefit_ref text not null,
    rule_version_id uuid not null,
    input_code text not null,
    source_coverage_id uuid not null,
    source_benefit_ref text not null,
    primary key (coverage_id, benefit_ref, rule_version_id, input_code, source_coverage_id, source_benefit_ref),
    foreign key (coverage_id, benefit_ref)
        references policy.coverage_benefits (coverage_id, benefit_ref) on delete restrict,
    foreign key (rule_version_id, input_code)
        references product.rule_benefit_inputs (rule_version_id, input_code) on delete restrict,
    foreign key (source_coverage_id, source_benefit_ref)
        references policy.coverage_benefits (coverage_id, benefit_ref) on delete restrict,
    check ((coverage_id, benefit_ref) <> (source_coverage_id, source_benefit_ref))
);

create index ix_dependency_origin on policy.benefit_dependencies
    (source_coverage_id, source_benefit_ref);

create table adjudication.run_benefit_checks (
    run_id uuid not null,
    input_code text not null check (btrim(input_code) <> ''),
    status_code text not null check (status_code in ('USED','ABSENT','EXCLUDED')),
    evidence_id uuid not null,
    primary key (run_id, input_code),
    foreign key (run_id) references adjudication.claim_calculations (run_id) on delete restrict,
    foreign key (run_id, evidence_id)
        references adjudication.run_evidence (run_id, evidence_id) on delete restrict
);

create table adjudication.run_benefit_sources (
    run_id uuid not null,
    input_code text not null,
    item_no integer not null check (item_no > 0),
    source_decision_id uuid not null,
    primary key (run_id, input_code, item_no),
    unique (run_id, input_code, source_decision_id),
    foreign key (run_id, input_code)
        references adjudication.run_benefit_checks (run_id, input_code) on delete restrict,
    foreign key (run_id, input_code, item_no)
        references adjudication.calculation_inputs (run_id, input_code, item_no) on delete restrict,
    foreign key (source_decision_id)
        references adjudication.decision_seals (decision_id) on delete restrict
);

create index ix_benefit_sources_decision on adjudication.run_benefit_sources
    (source_decision_id, run_id);
```

</details>
