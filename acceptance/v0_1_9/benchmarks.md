# 同一問題在業界是否存在

以下比較產品公開介面、概念模型與交換標準。原始網址、抓取內容雜湊及定位詞收在 [benchmarks.json](benchmarks.json)。CSV 每列列出可比範圍。沒有取得供應商私有資料庫、客戶配置或完整 ACORD 授權模型，因此無法判定內部約束或重現商用產品缺陷。

|問題|公開比對|判斷|
|---|---|---|
|拖吊、修車是否要虛構住院|GW 展示 Auto Body 受款資料與交易行。FH 允許請求行沒有就醫參照。|公開介面有無須提供就醫的路徑。無法證實後端是否共用一套原始費用表。|
|同一張憑證跨損失、跨給付分攤|OM 分開費用與損失給付。GR 區分查勘及修理準備金。FR 和 CM 可逐行處理。|支付或調整的粒度無法證明原件逐行判重與跨案控額。B070、B072、B120 同缺陷未知。|
|外幣收據、案件幣別、支付幣別|GM 允許不同層次使用不同幣別，也限制交易行。|同樣需要區分幣別。原幣費用能否換算後直接核付仍未知。|
|核定後撤銷最後一名代理人|GW 有受款人，FP 有逐行對帳受款人。|兩者都不足以回答付款前能否無人受領及阻擋舊授權。|
|寵物為物件型標的|FH 提供就醫參照，GW 示範非人身修車。|都未展示寵物就醫核付全程，無法判定。|
|失能多次認定、遡及更正|FI 涵蓋失能。GH 可檢索歷史事件。|無法證明能重播原決定或找齊全部受影響給付。|

## 證據索引


|代碼|官方資料|查到的字詞或基數|可支持的範圍|
|---|---|---|---|
|GW|[Guidewire ClaimCenter 202411](https://docs.guidewire.com/cloud/cc/202411/cloudapibf/cloudAPI/topics/112-CCFin/02-check-creating/c_POSTing-checks.html)|Auto Body、lineItems、payees、Supplement|車體付款範例有付款交易明細、受款人及費用類別。支援部分、最終及補付，未展示原始發票行和跨案分攤鍵。|
|GR|[Guidewire ClaimCenter 準備金](https://docs.guidewire.com/cloud/cc/202411/cloudapibf/cloudAPI/topics/112-CCFin/01-reserves/c_overview-of-reserves-in-ClaimCenter.html)|one coverage、one claimant、auto repair|事故曝險關聯一保障與一求償人，查勘和修理可分別提存準備金。|
|GM|[Guidewire ClaimCenter 多幣別](https://docs.guidewire.com/cloud/cc/202411/cloudapibf/cloudAPI/topics/112-CCFin/06-multicurrency/c_POSTing-multicurrency-information.html)|multicurrency、claim currency、reserve currency|啟用多幣別後，案件與準備金幣別可不同，各行仍受交易幣別限制。未展示原始外幣收據的逐行核賠。|
|GH|[Guidewire 歷史事件](https://docs.guidewire.com/cloud/cc/202411/cloudapibf/cloudAPI/topics/141-Framework/08_history-events/c_history-events.html)|history-events、CustomHistory|可檢索歷史事件。無法由此推定雙時態重播或所有受影響項目。|
|GP|[Guidewire PolicyCenter](https://docs.guidewire.com/cloud/pc/202411/cloudapibf/cloudAPI/topics/121-PCaccts/03-managing-bound-policies/c_querying_for_policies.html)|GET /policy/v1/policies|可依保單識別查詢保單。未證明與本模型採相同條款效期鍵。|
|FI|[FINEOS Claims](https://www.fineos.com/adminsuite/claims-management-software/)|Disability Insurance、Absence|公開頁涵蓋壽險、意外、健康、失能及缺勤，未公開逐次認定及給付關聯的實體鍵。|
|DC|[Duck Creek Claims](https://www.duckcreek.com/product/claims-management-software/)|Reserve、payments、audit trails|公開描述準備金、支付與稽核軌跡，未揭露逐筆受領改派或帳本約束。|
|OM|[OMG P&C Data Model 1.0](https://www.omg.org/spec/PC/1.0/PDF)|Expense Payment、Loss Payment、Expense Reserve、Expense Recovery、Loss Payee|給付區分損失與費用，另有費用準備金、費用回收及損失受款角色。無法由概念名稱推定供應商發票、求償人實支和理賠處理費共用明細。|
|CM|[CMS ERA／SPR](https://www.cms.gov/medicare/coding-billing/electronic-billing/health-care-payment-remittance-advice)|line or claim level adjustment、CARC|調整可在服務行或案件層級記錄原因碼。限美國醫療匯款語境。|
|FH|[HL7 FHIR R4 Claim](https://hl7.org/fhir/R4/claim.profile.json)|Claim.item 0..*、Claim.item.encounter 0..*、Claim.item.net 0..1、Claim.payee 0..1|請求行允許零至多次就醫，受款資訊在請求層。限醫療交換模型。|
|FR|[HL7 FHIR R4 ClaimResponse](https://hl7.org/fhir/R4/claimresponse.profile.json)|ClaimResponse.item.adjudication 1..*、ClaimResponse.payment 0..1|認列在項目下，付款資訊可另存。|
|FP|[HL7 FHIR R4 PaymentReconciliation](https://hl7.org/fhir/R4/paymentreconciliation.profile.json)|PaymentReconciliation.detail 0..*、PaymentReconciliation.detail.payee 0..1、PaymentReconciliation.detail.amount 0..1、PaymentReconciliation.detail.response 0..1|對帳明細可含受款方、金額和回應參照。無法據此證明請款前受領授權。|
