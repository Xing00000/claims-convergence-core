# 自負額如何從商品走到核賠

同一次事故有兩筆核損 30 萬、50 萬。約定為固定 5 萬與損失 10% 取大。跨區段共用時合計扣 8 萬，賠 72 萬。若兩個處所各自計算，合計扣 10 萬，賠 70 萬。這兩個案例使用同一份契約在不同生效期間的選項。可執行的路徑見 [PG18 驗收](acceptance/deductibles.py)。

## 商品設計

在給付規則發版前建立[區段及選項](domains/deductible_options.sql)。以下示範同一商品的 FIRE 和 FLOOD 使用同一組 CAT，投保時從中擇一。此例以 TWD 整元計價，`rule` 是 psql 已設定的規則版本 UUID。

```sql
begin isolation level serializable;
insert into catalog.deductible_sections values
 (:'rule','FIRE','CAT',1),(:'rule','FLOOD','CAT',2);
insert into catalog.deductible_options
 (rule_version_id,program,option_code,method,fixed_minor,rate_ppm,rate_basis,scope_kind,period_kind,minor_digits,priority)
values
 (:'rule','CAT','FIX','FIXED',100000,null,null,'POLICY','POLICY_YEAR',0,'LOSS_FIRST'),
 (:'rule','CAT','RATE','RATE',null,100000,'LOSS','SUBJECT','EVENT',0,'LOSS_FIRST'),
 (:'rule','CAT','MAX','MAX',50000,100000,'LOSS','POLICY','EVENT',0,'SECTION_FIRST'),
 (:'rule','CAT','SITE','MAX',50000,100000,'LOSS','LOCATION','EVENT',0,'LOSS_FIRST');
commit;
```

- 設有自負額的商品，投保明細的每一區段都要對到一組，每組選一個方案。不同區段可用不同組。免自負額可單列一組，只發布 NONE。沒有設定任何組的舊商品仍走原規則。
- FIXED 只填正整數固定額。RATE 只填比例與基礎。MAX 取高，MIN 取低，兩者都要有固定額及比例。比例以百萬分之一表示，100000 代表 10%。先算候選值，再套 `floor_minor`、`ceiling_minor`，實扣最多為當步剩餘金額。
- LOSS 取執行扣除步驟時的損失餘額。SUM_INSURED 取承保金額，INSURED_VALUE 取保險價值。後兩者使用投保的標的估值，限定 SUBJECT，避免在多標的共用時任選一個分母。LOCATION 必須有已確認的處所識別。
- 所有金額以契約幣別最小單位傳輸，精度 0 到 4，同一版商品選項及所選區段的額度池須一致。比例及分攤各自以整數或十進位運算，正數恰半向上取整。不得從浮點數還原金額。
- 商品設定選項後，依 [BR-84 / BR-85](README.md#br-84-與-br-85-的提交順序) 核准及凍結。選項屬於發布包和核准內容。理賠保存獨立驗算後的型別化投影，不載入商品編輯器。

## 適用與累計

|維度|選項|
|---|---|
|共用範圍|POLICY 跨該組的區段與標的，SECTION 依保障區段，SUBJECT 依標的，LOCATION 依處所|
|重算期間|EVENT 同一事故，POLICY_YEAR 以原始起保日為週年，CALENDAR_YEAR 曆年，TERM 本次契約期間，UNIT 單一審理單元|
|跨案扣抵順位|選項的 priority 與區段的 section_rank 都要進入商品核准包。LOSS_FIRST 先事故日、再區段順位。SECTION_FIRST 先區段順位、再事故日。數字小者優先。同順位同日依標的識別、事故參照、案號、給付參照升序決勝。須保存穩定的業務識別，字串採 UTF-8 和 C 排序。|
|單次理算順序|S 乘承保分攤比例 `share_ppm`，D 扣自負額，L 套該組給付上限 `limit_minor`。三步各一次，共六種排列。預設 SDL、分攤 100%、無組內上限|

例子為核損 200 萬、分攤 60%、自負額 20 萬。SDL 給付 100 萬，DSL 給付 108 萬。同一份約定只接受其中一種。L 只限本組累計給付。保單跨組的共用限額及原有給付上限仍在外層獨立檢核，超額須重新理算。

EVENT 要求每個單元採用一筆已核對的事故版本，多單元可以共用事故。事故認定方須事先依條款合併或區分事故。以同一事故 UUID 跨案辨識，不以報案件數代替事故數。2 月 29 日起保遇平年採 2 月 28 日，下一個閏年恢復 2 月 29 日。日期區間採左閉右開。

## 領域與部署

|領域|本地寫入與對外證據|
|---|---|
|商品|發布 offer，包含可選方案與區段對照。理賠另收完整簽核包。|
|投保|在 valuations 保存估值及處所。用 [Choice](services/deductibles.py) 和 [Local.save](services/pg_lifecycle.py) 選擇，投保送出時驗證並凍結全部明細。|
|核保|逐筆確認風險，另以 Acceptance 保存每組核准選項及證據。不同意可以拒絕投保。核准回執綁定整份投保摘要。|
|收費及保服|保服對照發布、投保、核保、實收才出單。以 policy_id 和版號在 deductible_choices 檢視表查閱該版選擇。|
|契變|使用 selection_hash 計算前一版與新選項的摘要。requests 帶 program 與 option_code。將 proposed 送核保，underwriting_reviewer 以 amendment_decisions 另作決定。amended 同時送契變與保服。契變獨立核准後送 approved，保服核對同一份提案，依序追加生效版本。|
|理賠|以事故日的 term、承保標的及已驗算商品重建規則。另收理賠證據與估損。核賠後才計入正式帳。|

同庫及分庫使用[相同投遞路徑](ports_pg18.py)。三個新增方向分別為 endorsements → underwriting、underwriting → endorsements、underwriting → policy_admin 的 amended 主題。最後一組沿用原有核保到保服帳號。建庫前建立 [relay 登入](acceptance/boundaries.py)，核保與契變使用不同覆核登入。投保、核保、契變的 deductible_menu 只讀本地收件，核保覆核者可由 deductible_reviews 查閱提案。理賠只需收到已選方案的代碼與累計起始版次。聯合發單與存證使用原有外部對照。

既有系統可實作相同的投遞介面，或只使用 [Python 函式](services/deductibles.py) 做試算。`total` 處理累計值，`assess` 計算單筆差額，`Adjustments` 定義讀取已生效條件及寫入結果的介面。PostgreSQL [轉接器](services/pg_deductibles.py) 會比較兩套計算結果。實際出單及核賠以各自的資料庫約束為準。

## 核賠、重送與重審

1. 完成事故日保障登錄、審理單元、核損證據、理算所採條件與事故版本。以最小單位整數傳入核損。理算建議金額、給付與帳戶扣抵沿用原本幣別的十進位主單位。
2. 在 SERIALIZABLE 交易中，以 `Deductibles(db).adjust(run_id, coverage_term_id, evidence_id, gross_minor)` 寫入。資料庫推導帳戶，鍵包含保單、規則版本、組別、選項、該組起始版、共用範圍及期間。計算每筆前後的累計差額，由正核損扣除自負、分攤及限額減項。只有正扣抵建立 BR-37 的 SHARED_DEDUCTIBLE 負數行。零元核給仍可累計，拒賠不得消耗。相同 run 及相同輸入可重送。
3. 以 `adjudication.deductible_results` 查閱公式、採用版本、證據、順位、前額和各項差額。驗算方獨立核對 RUN 封存包，再依原有流程審批。開啟 loss 能力的財產標的，另須逐筆附 decision_losses 和 loss_assessment_evidence。核損合計、事故、物件和證據必須一致。
4. 新案與重審都依已核准的商品順位重建累計。使用 [replay](services/convergence.py) 計畫每案金額及前額，審核後使用 [post](services/pg_deductibles.py) 整批封存。反向送入 FLOOD、FIRE 依然核給 47 萬、25 萬。按事故日優先的年度定額 10 萬，早案損失 8 萬、晚案 7 萬，早案賠 0、晚案賠 5 萬。
5. 原核損 30 萬改為 20 萬後，第二案要從賠 47 萬改為 48 萬，合計賠 63 萬。只換第一案會回滾。可由 `claim.v_deductible_history` 查扣抵和取代時間，另見[同案再採信、舊新帳戶沖回及差額](TEMPORAL.md)。
6. [驗收腳本](acceptance/deductibles.py) 用實際查核、估損、理算、核准與封存命令執行上述流程。執行 `python acceptance/boundaries.py` 可在同庫與分庫重現，另核對 17,568 組金額與順序。使用合成證據與測試商品，無外部銀行及真實保戶資料。

## 拒賠與零元核給

同一保單全期共用 100,000 上限，先扣 10% 自負額。首案核損 120,000 耗盡上限，後續十案各損失 10,000，核給均為零。首案事證撤回且拒賠獲准後，十案改為各付 9,000。漏掉最後一案時，延遲約束拒絕整批封存。原有零元核給保留順位，拒賠退出累計。重審依[前案、核定及實付明細](TEMPORAL.md)逐筆對帳。

## 導入前需要確認的約定

本版的契變只允許改選原商品已核准且既有估值足夠的選項。改選從生效版另開該組累計，往後改回原方案也另開。其他組及一般契變沿用原帳。範例費率不因改選而改變。跨方案結轉、補退費、跨幣別、依時間長度免賠、累進事故次數及多層自負額疊加尚需各自的契約與測試。

理賠依已收到的契約判斷。新增更早生效的版本會阻擋尚未封存的過期計算，已封存案件須走重審。事故真實性、估損憑證及商品適法性仍由授權人員或外部服務確認。此建庫器針對空庫。舊資料切換前要核對累計範圍、既有扣抵、起始順位、歷史規則及封存包。
