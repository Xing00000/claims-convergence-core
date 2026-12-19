# 單一核心與能力選配

建庫只有 `claims` 一個理賠入口。保單的險種名稱不決定資料庫結構。給付查核可以和財損同時啟用，例如員工保障附加工作場所財產保障。

|選項|實體能力|缺少時的處理|
|---|---|---|
|`benefit_checks`|個別判準、事故、證據、決定和分期查核|拒絕需要 DECISION、INSTALLMENT 或 BOTH 查核的規則|
|`medical`|就醫、診斷、手術、量表和歷史|拒收量表及相依規則|
|`loss`|財損、責任、巨災、地點、抵押權|拒收巨災及相依規則|
|`reserves`|準備金批次、逐段換匯、授權與回報|不建立準備金表與核准觸發器|
|`payment_options`|豁免、贖回、抵銷、匯率與代收|禁止相依豁免與抵銷。會計及財務仍可獨立部署|

醫療與財損同時啟用才安裝 encounter_objects。共同的他保協調、限額占用、團體資格及契約映射保留在基礎表中，供重播外鍵使用。死亡、生存與失能相關的共通事實也留在基礎表。這五項為目前能實體裁切的邊界。

```bash
# 只建共通資料
awk -f build_pg18.awk claims --capabilities > base.sql
# 任意組合
awk -f build_pg18.awk claims --capabilities benefit_checks medical reserves > selected.sql
# 省略選項代表全部啟用
awk -f build_pg18.awk claims > claims.sql
```

以 `select claim.capabilities_v1()` 檢查安裝結果。商品發布者在 `catalog.calculation_rule_versions.required_capabilities` 明列依賴。理賠的獨立驗算者須核對必要能力、實際成品和取得的證據。缺少依賴、未知事實或不支援的元件時整筆收件回滾。沒有安裝實體表的地方，部分既有查詢使用唯讀空檢視表維持欄位型別。不能把空結果當成給付資格證明。

## 舊模型的資料銜接

[原始基準](https://github.com/Xing00000/claims-convergence-core/tree/76fb0a8fa5bdbd94d558532cb632b4b5d6721938)保留舊建置與說明。原先獨有的五張查核表已併入[給付查核能力](domains/benefit_checks.sql)。產品判準增加 check_scope。個人透過 subject_parties 對照人員，團體透過審理當次採用的投保名冊取得被保險人。標的 UUID 和當事人 UUID 分別管理，不能假設相同。

舊資料庫須另做映射、移轉與核對。尤其是原始保單號、保障標的、名冊歷程、條款版本、查核證據、付款冪等鍵和已封存結果。建庫器只接受新庫，無就地升降級選項。切換前應按舊鍵核對歷史重播與未結金額，不能重新發布舊規則冒充歷史版本。
