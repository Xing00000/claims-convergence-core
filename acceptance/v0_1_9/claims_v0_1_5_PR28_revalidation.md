# v0.1.5｜PR #28 合併後條款反證複核

**驗收結論：建議暫緩宣告可完整重現、精確追查及端到端核賠。** 六項都有實質改善。最嚴重的是正確的手術療養金沒有合適的來源關係、物件型寵物醫療遭舊檢核拒絕、抵押優先清償與實際受款可以不一致。另有一項跨幣別條件性阻斷。

[合併提交](https://github.com/Xing00000/claims-convergence-core/commit/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab)　[通用版](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L1-L3)　[壽險精簡版](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L1-L3)　[Arcpoise 語料](https://github.com/Xing00000/Arcpoise/tree/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources)

兩份模型的 Git blob 雜湊與合併提交一致。本次重讀七份正規化文本，包括富邦人壽三份商品條款、商火兩份附加條款、寵物與電動營業車兩份參考條款。後兩份僅用作通用模型的情境，個別商品仍以簽發契約、附表與批註為準。未回查原始 PDF。靜態比對表鍵、檢視表、觸發條件及數值，不執行資料庫。下文「拒絕」與「放行」指所列條件的推導，未聲稱已執行完整交易。

## 六項修正的實際邊界

|原項目|現在能做到|未通過的反證|適用範圍|
|---|---|---|---|
|D1 他保追查|首報可按費用行命中，無命中可待查，直接命中可連回複查|更正移除舊行時，僅有申請關聯的舊單元可能遺漏|兩版|
|D2 手術更正|原處置鍵可保留兩個版本的場次與側別|缺場次或部位未必被擋，從屬百分比給付也無法正確連回來源|兩版|
|D3 部分退匯|同一付款退 15 再退 5，可保留實付 40，按行追查|退回生效日與公司得知時間無法區分，舊利息計算未固定退匯集合|兩版|
|D4 費用歸屬|複合外鍵可擋收據行串錯，分項可分幣|實支上限仍比較原幣數字與案件幣金額|兩版|
|D5 受診標的|就醫版本可連承保物件、證據與審理單元|舊核賠檢核仍拒絕一般物件型寵物費用及醫療認定|通用版|
|D6 抵押權|已登錄債權可按期限和順位計算優先額|優先額正確仍可分錯受款人，付款和證明未分到債權|通用版|

## 優先修正的反例

### 1　P0　按手術給付計算療養金，不能當成扣抵

[綜合住院第十二條第五至七款](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L156)　[每單位限額](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L280-L290)　[手術百分率](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L301-L308)

一單位，其他限制不影響結果，且實支充分。手術費給付 5,000 × 82%＝4,100，手術出院療養金 4,100 × 30%＝1,230。更正為 58% 後應分別為 2,900 和 870。兩筆差額分別為 −1,200 和 −360。病房給付 100 衍生出院在家療養金 60，是第二個相同結構的反例。

[通用規則](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L13835-L13854)及[壽險規則](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L12161-L12180)要求 benefit_dependencies 引用四種協調模式之一。[通用核賠檢核](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19259-L19312)與[壽險核賠檢核](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L16952-L17005)在有來源時要求拒賠或扣除既往給付。以 1,230 為扣抵前金額、來源 4,100，差額模式得到 0。雖然 calculation_prior_awards.line_no 可空，總額扣抵檢查依舊存在。另把 4,100 存為普通數字可以算出正確數字，卻失去來源決定外鍵和 [PRIOR 追查邊](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21284-L21303)。

**更正先前結論**　上次 R03 的算術正確，我將它評為完整支援是錯誤的。應明確區分「作為計算基礎」與「扣抵」。驗收須同時保留原決定、實際採用的來源版、計算結果及更正後的下游候選。另測原先拒賠改為核給，因為 v_prior_awards 只取正額，零額時不能只靠既有引用找下游。

### 2　P0　寵物可登記受診，卻無法按正常費用路徑核賠

[指定獸醫院版第十八至二十條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E5%AF%B5%E7%89%A9%E7%B6%9C%E5%90%88%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE_%E6%8C%87%E5%AE%9A%E7%8D%B8%E9%86%AB%E9%99%A2%E7%89%88.txt#L199-L210)　[申領及轉診文件](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E5%AF%B5%E7%89%A9%E7%B6%9C%E5%90%88%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE_%E6%8C%87%E5%AE%9A%E7%8D%B8%E9%86%AB%E9%99%A2%E7%89%88.txt#L226-L230)

同一飼主有甲、乙兩隻寵物。甲以 PROPERTY 承保、沒有團員資料，飼主作事故關係人。指定獸醫院為甲診治，收據、晶片與就醫版本均相符。[新檢核](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21672-L21696)可核對受診標的，但 [insured_person](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L16937-L16940) 只取主體或團員。依[標的子型排他](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L16801-L16814)，甲不能同時是 PARTY 或 LIABILITY。

因此 [check_run_context](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L18819-L18828) 中「飼主＝被保險人」為未知，責任險分支為假，IS NOT TRUE 成立，[核賠前觸發器](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19051-L19052)拒絕這筆費用。[review7](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L18081-L18088) 對診斷、處置及量測也有同類限制。另有分類衝突，[v_receipt_care](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17577-L17594) 優先取 encounter_type，VETERINARY 會蓋過收據行的 INPATIENT，可能把住院標為非住院。

**驗收**　物件型受診者應依已採用的就醫版本核對標的，分開記錄受診對象與門診、住院、手術型態。甲的合法申請應能核賠，換為乙的晶片要被拒絕。再測同日不同病、第 14 日換指定院、皮膚疾病僅限門診及非指定院轉診證據。轉診要求僅適用相關商品。

### 3　P0　優先清償算對，實際受款仍可能錯

[商火抵押權附加條款第一至六條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E6%8A%B5%E6%8A%BC%E6%AC%8A%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L4-L21)

單一合格抵押權、債權 60、保險金 100，抵押權人沒有其他受益資格。先把 priority_settlements.allocated 正確填 60，再將 beneficiary_findings 和後續分配一致填為抵押權人 80、被保險人 20。

- [優先順位檢查](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21728-L21745) 計算出的 60 正確。
- [債權人權利檢查](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19635-L19643) 只在 60 大於 80 時拒絕。
- [分配總額與入帳](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19717-L19721) 看見 80＋20＝100，兩人的權利與各自入帳也相符。

三項檢核不能排除多付抵押權人 20。若欠費且通知後第 16 日才代繳，即使優先額為 0，同樣不能由上述檢核保證優先權沒有被變相執行。

**驗收**　將分配中用於清償的部分明確連到債權，明列其他獨立受益權，不能一概禁止雙重身分。再以同一債權人持有兩筆債權測試。[繳款查詢](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21750-L21777) 按分配版與債權人配對，缺每筆實付實際沖抵哪項債權的數額。第一筆付款不得啟動尚未受償債權的十日期限。第四條另要求保險公司收到證明後交付被保險人，現有收件狀態不能代替送交紀錄。

### 4　條件性 P0　跨幣別金額換算正確仍可能被擋

[全鑫第七條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L94-L108)　[計畫一](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L386-L392)

假設進件規則接受外幣收據，非健保身分住院一天，合格病房費 100 美元，核定匯率 32，案件幣新臺幣，無他保。3,200 × 75% − 1,000＝1,400，低於限額 2,000。外幣與匯率為測試假設，條文並未指定此匯率。

[通用字典](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L10365)及[壽險字典](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L9104)將 run_expenses.recognized 定為原幣，[費用檢查](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L18221-L18228)限制不能超過原幣分攤的 100。但[通用](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L18089-L18091)及[壽險](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L15815-L15817)直接比較案件核給與認列原幣總數，1,400 大於 100 會遭拒絕。把認列額改填 3,200 又超過原幣分攤。新設的 [run_payment_expenses](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21196-L21210) 只處理他保扣抵，沒有他保時仍有這個問題。

**驗收**　逐行保存原幣耗用與案件幣認列的對應及換算依據。測試異幣、同幣、兩種原幣混合及匯率更正。若業務明定只接受同幣，則應在進件端明確限制。

## 追查與歷史重現還有四個邊界

### 5　他保更正移除舊行，部分命中仍會漏列

[全鑫第七、十二條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L94-L101) [例外](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L220-L227)　[通用追查](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21393-L21407)　[壽險追查](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L18588-L18602)

外部事件 P1 原掛收據第 1 行，P2 改掛第 2 行。A 與 B 分別只有第 1、2 行的申請關聯，均有待複查決定，但尚未採用 run_expenses 或 run_other_payments。設定兩者無共用額度、既往給付或保單關係。P1 曾命中 A，P2 必須同時通知 A 解除舊判斷、B 查新給付。

現行 SQL 會在費用採用路徑追查歷版，申請路徑卻只比 n.payment_id。P2 僅直接命中 B。[未路由清單](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21450-L21456) 因已有候選不再列出 P2。即使[保單候選](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21423-L21434)擴大範圍，[複查來源](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21609-L21620)仍要求實際命中 v_impacted_decisions22。應分別核對舊行、新行及其下游。這是部分命中的精確性問題，並非第一次補報仍一律漏列。

### 6　手術版本已可還原，但不保證必要資訊齊全

[綜合住院第十二條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L152)　[通用](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L21655-L21668)　[壽險](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L18833-L18846)

同一住院出現兩項處置，費用充分。若經認定同次同位置多器官，按 82% 為 4,100。若分兩次，合計 7,000。差 2,900。session_check15 用內連接檢核已有場次的列，第二段只要求有相符處置版本。缺場次或缺部位不一定觸發錯誤。應對需要比較部位的規則要求足夠證據或明確的待查處置，避免把未知當不同。一般非手術處置仍可不填。

### 7　部分退匯能正確算當前餘額，舊利息依據仍有時間缺口

[綜合住院第十一條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L111-L115)　[通用退匯](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17149-L17190)　[壽險退匯](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L14893-L14934)

單筆實付 60，退 15 再退 5，淨付 40。另一分配實付 40 不受影響。改判 42／28 後，甲補 2、乙溢付 12，這個反例已修正。另設 6 月 10 日退回 20、銀行 6 月 20 日才通知、6 月 15 日已作利息決定。與 6 月 10 日即知悉的世界相比，6 月 15 日能採用的事實不同。

退匯只有 returned_on，沒有登錄時刻。[計息檢核](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L17955-L17962)按實付日與退回日回算，[利息理算](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15785-L15796)沒有固定採用的退匯版本集合。可讀到舊結果，無法只靠這些關聯證明當時已知哪筆退匯。建議保留系統登錄時點和採用清單。是否重新起息仍須另核對期限及歸責，銀行退匯是工程情境。

### 8　兩筆尚未申請的給付，可能重用同一筆過帳解除保留

[全鑫第十二條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L226-L227)　[年度上限](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L402)　[通用](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19426-L19449)　[壽險](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/life_claims_simple_v0_1_5.md#L17119-L17142)

計畫一年度上限 750,000，已有 730,000。兩筆未申請權利各保留 10,000。第一筆實際過帳 10,000，第二筆仍應保留，餘額應為 0。若兩個 hold_id 同指第一筆正額決定轉 POSTED，[狀態約束](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L15513-L15524)與過帳檢核僅要求同帳戶存在正額異動，不核對本次消耗的權利與數量。兩筆均釋放後帳面會多出 10,000。應讓一次過帳可合法分攤多筆保留，同時限制總沖抵量及權利匹配。

## 上輪另外三個情境

|條款|反證及判定|
|---|---|
|[憶心相守第十五條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L213-L223)|給付後終止。[實付效果檢查](https://github.com/Xing00000/claims-convergence-core/blob/256b0dca2474c7b377eeab3ff1b1ed5f5b0476ab/insurance_claims_v0_1_5.md#L19666-L19685)驗證來源有正額本金、保障在同一保單，不能證明條款所定全部應終止保障已處理。分次付款更要明訂判定時點。|
|[製造業營業中斷第五至七條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E7%87%9F%E6%A5%AD%E4%B8%AD%E6%96%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE(%E8%A3%BD%E9%80%A0%E6%A5%AD%E9%81%A9%E7%94%A8).txt#L50-L68)|連續五個工作天與五個日曆天不同。工作曆更正把第六工作日變第五日，若該日合格損失扣除減損後為 10 萬，應改為 0。仍須保留採用的工作曆、日別依據及外部版本。|
|[營業用電動車第十二條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-auto/normalized/%E7%87%9F%E6%A5%AD%E7%94%A8%E6%B1%BD%E8%BB%8A%E4%BF%9D%E9%9A%AA_%E9%9B%BB%E5%8B%95%E8%BB%8A%E5%B0%88%E7%94%A8_%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L757-L777)|保額 100 萬、未滿一個月，折後 92 萬。修費 689,999 與 690,000 分別在門檻下及門檻上。選擇方案後，仍須核對現金方案繳銷證明或修復方案回勘、付款及終止順序。|

## 驗收建議

先讓正確交易走完核賠與分配，再用只改一個條件的錯誤交易確認能被拒絕。之後把相同資料分別放進「決定前已知」與「決定後追溯補登」兩條時間線。驗收時同時比對原決定金額、採用版本、需複查的單元集合、受款人及未付餘額。單獨的金額斷言或候選總筆數都不足以證明上述性質。

