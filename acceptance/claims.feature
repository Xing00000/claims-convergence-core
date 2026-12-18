Feature: 保險給付與理賠履行逐案驗證 v0.1.9

  # 執行 python acceptance/verify.py。附註含適用版本、依據及可選的數值試算。
  # I 通用版，L 壽險精簡版，IL 兩版皆適用。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L38"}
  @I38 @exp @limit
  Scenario: I38 停用醫療，喪葬費一行 30,000，兩項申請共用
    Given 停用醫療，喪葬費一行 30,000，兩項申請共用
    When 檢查原始支出、合法性及同池重複、累計、跨年及併發限額
    Then 可以逐項認列。同池 20,000 加 15,000 超額，應拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L39"}
  @I39 @exp @med
  Scenario: I39 一行 8,000 分兩段住院 5,000 與 3,000
    Given 一行 8,000 分兩段住院 5,000 與 3,000
    When 檢查原始支出、合法性及同池重複、就醫實際配對與混合分類
    Then 各段獨立。第二段認列 3,001 應拒絕。就醫關聯未齊時禁止核付要求該關聯的商品

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L40"}
  @I40 @exp @proof
  Scenario: I40 一張單附發票和付款證明
    Given 一張單附發票和付款證明
    When 檢查原始支出、合法性及同池重複、原件真偽及正本資格
    Then 來源兩列、費用一行。憑證版本缺採用證據時拒絕封存

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L41"}
  @I41 @exp @item
  Scenario: I41 非醫療費用套用另一案件的申請行
    Given 非醫療費用套用另一案件的申請行
    When 檢查原始支出、合法性及同池重複、漏審及錯派
    Then 審理單元與申請行不符，拒絕封存

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L42"}
  @I42 @exp @impact @version
  Scenario: I42 更正原行後查舊決定
    Given 更正原行後查舊決定
    When 檢查原始支出、合法性及同池重複、遲到資料與未曾採用的關聯、當時可見性及完整重播
    Then 採用原版本，另列出需重審的單元，保留原決定及支付歷程

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L101"}
  @I101 @recipient @death
  Scenario: I101 未成年受益人甲應領身故 60 萬、意外身故 120 萬，皆由監護人乙代領，尚未請款
    Given 未成年受益人甲應領身故 60 萬、意外身故 120 萬，皆由監護人乙代領，尚未請款
    When 檢查代理憑證、改派及未付額、死亡版本、證據時序及近因採信
    Then 乙查到兩個給付項目共 180 萬，甲仍為兩項受益人。無監護憑證拒絕封存

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L102"}
  @I102 @recipient @pay
  Scenario: I102 同一分配 60 萬由乙領 40 萬、丙領 20 萬
    Given 同一分配 60 萬由乙領 40 萬、丙領 20 萬
    When 檢查代理憑證、改派及未付額、預占、超付及重送
    Then 乙請款 41 萬拒絕，即使整筆仍有 60 萬。兩人各依自己的受領鍵分單

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L103"}
  @I103 @recipient @pay @version
  Scenario: I103 乙已實付 15 萬後，由丁接手乙的剩餘權限
    Given 乙已實付 15 萬後，由丁接手乙的剩餘權限
    When 檢查代理憑證、改派及未付額、預占、超付及重送、當時可見性及完整重播
    Then 新版分配丁 25 萬、丙 20 萬。乙原實付仍指向舊版，舊鍵新請款拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L104"}
  @I104 @recipient @pay
  Scenario: I104 乙有 5 萬在途或同時兩人變更收款安排
    Given 乙有 5 萬在途或同時兩人變更收款安排
    When 檢查代理憑證、改派及未付額、預占、超付及重送
    Then 先處理在途結果。兩筆換版只能有一個直接後繼。衝突後重讀與重試

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L105"}
  @I105 @recipient @interest
  Scenario: I105 本金 60 萬、利息 3,000，將全部填入本金
    Given 本金 60 萬、利息 3,000，將全部填入本金
    When 檢查代理憑證、改派及未付額、起息、停息及重新分段
    Then 本息分別守恆，拒絕。部分付款或退匯按原受領鍵重算

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L106"}
  @I106 @recipient @request @joint
  Scenario: I106 同一人同時受領兩位受益人的給付
    Given 同一人同時受領兩位受益人的給付
    When 檢查代理憑證、改派及未付額、兩庫送達、回報順序與冪等、聯名收款防止重計
    Then 可合併請款，依受領鍵回查不同分配與受益人。僅聯名具名不得重複計額

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L118"}
  @I118 @award
  Scenario: I118 BR-75 商品給付
    Given BR-75 商品給付
    When 核對第 1 階段寫入前提
    Then 每一 benefit_rules 版本發布前建立 award_requirements，採信要求、上限形式及條款依據隨規則版凍結。變更另建規則版本

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L119"}
  @I119 @event
  Scenario: I119 BR-77 收件及審理
    Given BR-77 收件及審理
    When 核對第 2 階段寫入前提
    Then 先建案，案件第一事件 RECEIVED。建立審理單元後第一事件 OPENED。時間不得晚於理算、決定、分配。未結案仍可登錄其他中間狀態，結案與重開沿用既有檢查

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L120"}
  @I120 @death
  Scenario: I120 BR-76 身故證據
    Given BR-76 身故證據
    When 核對第 3 階段寫入前提
    Then 同筆交易先寫 death_finding_evidence 後寫 death_findings，每次查證至少一份已收到的憑證，證據集隨即封存。更正或撤銷追加較晚查證

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L121"}
  @I121 @family
  Scenario: I121 BR-78 額度
    Given BR-78 額度
    When 核對第 4 階段寫入前提
    Then 家庭 FAMILY 及團體 GROUP 先登實際成員、異動與資格證據，再按各採計日綁定 run_memberships。保留款可先於立案建立，轉用前以 hold_assignments 指定審理單元

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L122"}
  @I122 @version
  Scenario: I122 BR-79 理算
    Given BR-79 理算
    When 核對第 5 階段寫入前提
    Then 先提交來源，再以 SERIALIZABLE 建立理算。物化本次可見性，綁定事實、給付基礎、成員及憑證後才可封存。若觸發 40001，整筆交易重新讀取與重試

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L123"}
  @I123 @award @death
  Scenario: I123 BR-75、76 核賠
    Given BR-75、76 核賠
    When 核對第 6 階段寫入前提
    Then 封存前驗證給付依據，決定前驗算給付金額，封印前登錄採信的死亡及原因。拒賠可不採信死亡事實，有填仍須核對

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L124"}
  @I124 @ratio
  Scenario: I124 BR-71 受益權
    Given BR-71 受益權
    When 核對第 7 階段寫入前提
    Then 正額分配必填核定條件。偏離契約時需明確指出 allocation_override_evidence，不得僅填原因。已付追收與同額更正另見下文

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L125"}
  @I125 @recipient
  Scenario: I125 BR-81 受領
    Given BR-81 受領
    When 核對第 8 階段寫入前提
    Then 逐分配核定收款人、本息和代領依據。先確定受領明細，再用受領明細鍵預占。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L126"}
  @I126 @request @finance
  Scenario: I126 BR-74 請款
    Given BR-74 請款
    When 核對第 9 階段寫入前提
    Then 兩版共用財務參考庫。請款核准、執行、實付及取消均由財務控制。理賠按對外事件序號核銷

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L163"}
  @I163 @request @recipient @interest @death
  Scenario: I163 四行請款
    Given 四行請款
    When 檢查兩庫送達、回報順序與冪等、代理憑證、改派及未付額、起息、停息及重新分段、死亡版本、證據時序及近因採信
    Then 同一收款人、兩個審理單元分別核定身故 60 萬與意外身故 120 萬。各自完成分配、應付期限規則、文件齊備認定、付款期限及證據。分別寫入遲延利息計算與計息區段、授權、核定及結算調整，使用相同授權鍵，按累計差額入帳 3,000、6,000。先核准結算，兩筆分配各自核定同一收款人的本息，再引用兩個受領明細鍵以同一請款預占 603,000 與 1,206,000，利息欄各填 3,000 與 6,000。查兩端各四行合計 1,809,000，禁止直接繞過利息決定

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L164"}
  @I164 @request @decision @pay
  Scenario: I164 改判後原單
    Given 改判後原單
    When 檢查兩庫送達、回報順序與冪等、覆核分權與逐項准駁、預占、超付及重送
    Then 先保存原單明細鍵、用途及金額。原 60 萬已付，同一人同一權利日重審改核 65 萬，引用原決定及原分配，按 REASSESSMENT 登錄累計權利 65 萬與相同期次義務，僅新增 5 萬給付及分配。新單 5 萬且原單逐鍵不變。另測同核賠未付重分與已付追收

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L165"}
  @I165 @version @impact
  Scenario: I165 併發
    Given 併發
    When 檢查當時可見性及完整重播、遲到資料與未曾採用的關聯
    Then 交易甲先寫事實更正但不提交，乙建立理算採用舊版並提交，再提交甲。乙後續封存、覆核仍採舊版，新理算可見更正，受影響清單能追到乙。另測取消與執行競爭、保留款重用

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L166"}
  @I166 @event @death @family @award @split
  Scenario: I166 拒絕路徑
    Given 拒絕路徑
    When 檢查事件時序與結案條件、死亡版本、證據時序及近因採信、家庭或團體成員有效期、上限或倍數的條款依據、新舊受益權、分期及守恆
    Then 空事件、錯誤標的、遲到死亡證據、全數排除、無契約上限依據、錯誤群組、無變動更正、無關決定過帳、補寫已入帳平衡分錄、取消後付款、直接清空歷程都應失敗

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L331"}
  @I331 @ratio @split
  Scenario: I331 100 萬按 3/5、2/5，寫成 50 萬、50 萬
    Given 100 萬按 3/5、2/5，寫成 50 萬、50 萬
    When 檢查順位、比例及尾差、新舊受益權、分期及守恆
    Then 總額雖相同，比例核對拒絕。60 萬、40 萬通過比例檢查

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L332"}
  @I332 @ratio @split
  Scenario: I332 三人均分 100 元，精度 0
    Given 三人均分 100 元，精度 0
    When 檢查順位、比例及尾差、新舊受益權、分期及守恆
    Then 依鍵序分 34、33、33。比例和超過或不足 1 均拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L333"}
  @I333 @ratio @group @term
  Scenario: I333 同保單身故給付及意外給付指定不同，或團險另一成員
    Given 同保單身故給付及意外給付指定不同，或團險另一成員
    When 檢查順位、比例及尾差、個別成員資格與權益、效期邊界及追溯批改
    Then 錯用指定版本拒絕。順位遞補須留原因及依據

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L334"}
  @I334 @recipient @request @interest
  Scenario: I334 同一受款人收身故本金 60 萬、意外本金 120 萬、兩筆利息 3,000 及 6,000
    Given 同一受款人收身故本金 60 萬、意外本金 120 萬、兩筆利息 3,000 及 6,000
    When 檢查代理憑證、改派及未付額、兩庫送達、回報順序與冪等、起息、停息及重新分段
    Then 財務單一受款查詢取得四行、兩個給付項目，合計 1,809,000。代領不得改受益人

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L335"}
  @I335 @request @refund
  Scenario: I335 改判後重送原請款、重複回報、先付後受理、撤單後實付、回報與憑證不同單
    Given 改判後重送原請款、重複回報、先付後受理、撤單後實付、回報與憑證不同單
    When 檢查兩庫送達、回報順序與冪等、退匯拆分與原行對應
    Then 原行鍵與用途維持不變。重送不得再付，其餘異常不得入帳

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L336"}
  @I336 @finance @request
  Scenario: I336 單獨建財務庫或理賠庫
    Given 單獨建財務庫或理賠庫
    When 檢查跨庫對帳及入帳凍結、兩庫送達、回報順序與冪等
    Then 各自 DDL 不依賴另一庫。財務使用者無理賠庫權限亦可查給付用途

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L460"}
  @I460 @diagnosis @assess @term
  Scenario: I460 A、B 共用診斷。B 等待期未滿，建議拒賠卻直接核准
    Given A、B 共用診斷。B 等待期未滿，建議拒賠卻直接核准
    When 檢查診斷與各條款認定分離、同日多次認定、差額及採用版、效期邊界及追溯批改
    Then review7 阻擋。合法例外須有事前授權。A 不變

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L461"}
  @I461 @interest @doc
  Scenario: I461 1/05 齊備，1/20 到期，2/10 才核定
    Given 1/05 齊備，1/20 到期，2/10 才核定
    When 檢查起息、停息及重新分段、各受益人文件及付款期限
    Then 1/05 可存 PAYMENT，1/21 即可依 v_current_deadlines 查詢逾期，不需要 allocation

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L462"}
  @I462 @surgery @impact
  Scenario: I462 手術原排除，補證後歸入審理單元
    Given 手術原排除，補證後歸入審理單元
    When 檢查同場同部位與限次、遲到資料與未曾採用的關聯
    Then 追加 candidate_results，重審結案核對最新一筆

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L463"}
  @I463 @decision @interest
  Scenario: I463 同日同人 A 從三萬降至兩萬，B 從兩萬升至三萬
    Given 同日同人 A 從三萬降至兩萬，B 從兩萬升至三萬
    When 檢查覆核分權與逐項准駁、起息、停息及重新分段
    Then 按兩個 obligation_id 分別沖減或追收一萬、補付一萬。只入淨額零會失敗

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L464"}
  @I464 @interest @pay
  Scenario: I464 本金十萬、已核息兩千，匯六萬含息兩千
    Given 本金十萬、已核息兩千，匯六萬含息兩千
    When 檢查起息、停息及重新分段、預占、超付及重送
    Then 實付本金五萬八千，後續本金上限四萬二千。純本金匯六萬時上限四萬

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L465"}
  @I465 @interest @decision
  Scenario: I465 本金結清，尚無利息判斷
    Given 本金結清，尚無利息判斷
    When 檢查起息、停息及重新分段、覆核分權與逐項准駁
    Then check_completion 阻擋。補零額結論或完成有息履行後再結案

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L466"}
  @I466 @interest @recover
  Scenario: I466 已付利息兩千，改判一千五百
    Given 已付利息兩千，改判一千五百
    When 檢查起息、停息及重新分段、追回與更正區別
    Then 利息應收五百，本金不變。實收五百後應收歸零

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L467"}
  @I467 @recover
  Scenario: I467 七月追三萬、八月追兩萬，已收兩萬全歸七月
    Given 七月追三萬、八月追兩萬，已收兩萬全歸七月
    When 檢查追回與更正區別
    Then 七月未收一萬、八月兩萬。撤銷八月只沖兩萬。若已收歸八月則不得再沖該來源，改判應補付兩萬

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L477"}
  @I477 @diagnosis @decision
  Scenario: I477 共同診斷 D1，附約 A的初期癌症
    Given 共同診斷 D1，附約 A的初期癌症
    When 採用A1 判為初期，A2 等待期通過
    Then 核准 100,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L478"}
  @I478 @diagnosis @decision
  Scenario: I478 共同診斷 D1，附約 A的重度癌症
    Given 共同診斷 D1，附約 A的重度癌症
    When 採用A3 未達重度定義
    Then 拒賠

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L479"}
  @I479 @diagnosis @term @decision
  Scenario: I479 共同診斷 D1，附約 B的首次癌症
    Given 共同診斷 D1，附約 B的首次癌症
    When 採用B1 符合首次，B2 等待期未滿
    Then 拒賠，保留 B1 符合的結論

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L480"}
  @I480 @diagnosis @term @decision
  Scenario: I480 共同診斷 D1，附約 C的一次金
    Given 共同診斷 D1，附約 C的一次金
    When 採用C1 符合舊版定義
    Then 核准 200,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L499"}
  @I499 @other @impact
  Scenario: I499 D1 首次他保給付
    Given D1 首次他保給付
    When 檢查他保是否實付及沖回、遲到資料與未曾採用的關聯
    Then 先登外部給付與憑證，按收據行登 other_payment_expenses。以 OTHER 和 payment_id 查 v_impacted_units23，涵蓋曾引用該費用的理算、申請行及其下游，未命中則查 v_unrouted23。部分命中仍須核對未配對行。由 other_payment_reviews 連回原決定。與 CHANGE 同時存在時 v_review_deltas22 仍每次複查一列。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L500"}
  @I500 @surgery @version
  Scenario: I500 D2 同一手術更正
    Given D2 同一手術更正
    When 檢查同場同部位與限次、當時可見性及完整重播
    Then 同一交易先寫 fact_changes、change_sources，再按 change_id 寫 procedure_encounters 及 procedure_sites，最後寫 h_procedures。延後外鍵檢查到提交，版本完成後禁止補行。每版寫完整部位集合。原 procedure_id 不變，從 run_fact_changes 回查當次版本。修正場次或撤除側別都須另建版本。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L501"}
  @I501 @refund @pay
  Scenario: I501 D3 部分退匯
    Given D3 部分退匯
    When 檢查退匯拆分與原行對應、預占、超付及重送
    Then 原付款保留。部分退匯只重開涉及的審理單元，未退回的其他分配不重開。整筆退匯可沿用 payout_reversals。逐次則同交易寫 payment_returns 與 payment_return_lines，每次使用不同銀行憑證。兩途徑互斥。v_payment_parts 的一筆付款分配現在可能有多行，歷史查詢按實付日與各次退回日切分，當前淨額只加總 reversed_on 為空者。RETURN 以 return_id 追查受影響項目及利息。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L502"}
  @I502 @other @exp
  Scenario: I502 D4 同費用扣抵
    Given D4 同費用扣抵
    When 檢查他保是否實付及沖回、原始支出、合法性及同池重複
    Then 先登 run_expenses 與 run_other_payments，再寫 run_payment_expenses。兩端以同一收據行連接，按分攤保存收據原幣、他保原幣及案件幣。封存核對各幣上限及合計。同幣必須相等，異幣匯率、精度與換算仍須核實採用的匯兌證據。非費用型給付且沒有費用列時不要求虛構收據。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L503"}
  @I503 @pet @med
  Scenario: I503 D5 非人身受診標的
    Given D5 非人身受診標的
    When 檢查非人身就醫與契約範圍、就醫實際配對與混合分類
    Then 啟用 medical 與 loss。就醫類別 VETERINARY 須先登 change_sources 及 encounter_objects，再寫 h_medical_encounters。標的取自 subject_properties。更正後以新舊版本找回原採用案和新標的候選。封存時核對就醫歸屬及審理單元，不能以同一飼主作為合併依據。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L504"}
  @I504 @mort @split
  Scenario: I504 D6 抵押權優先
    Given D6 抵押權優先
    When 檢查受償順序與上限、新舊受益權、分期及守恆
    Then 啟用 loss，理算前登 mortgage_rules 的時區與兩種期限。每一登錄債權依分配版登 priority_settlements 與 mortgage_findings，清償完畢或不適用的債權按證據核定餘額。核對嚴格先後順位，保費未清時須在通知後約定期限內代繳才有優先額。重分配前先釐清舊版在途款。清償後用 mortgage_proofs 留證，v_mortgage_proof_status15 列明期限、待收及遲交。此規則限逐順位且無同順位比例分攤的商品。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L588"}
  @I588 @event
  Scenario: I588 案件 09:00 開立、11:00 重開
    Given 案件 09:00 開立、11:00 重開
    When 單元事件 10:59
    Then 拒絕。單元不得早於本輪案件起點。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L589"}
  @I589 @event
  Scenario: I589 最後單元事件 14:00
    Given 最後單元事件 14:00
    When 案件 13:59 結案
    Then 拒絕。案件結案須涵蓋全部已登錄單元事件。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L590"}
  @I590 @event @decision
  Scenario: I590 本金重審 15:00
    Given 本金重審 15:00
    When 沿用 15:00 決定結案
    Then 拒絕。跨串流同時點無先後證據，要求較晚的新決定。行政重開仍可沿用。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L591"}
  @I591 @event @pay
  Scenario: I591 付款序號 1 在 16:00
    Given 付款序號 1 在 16:00
    When 序號 2 在 15:59
    Then 拒絕。序號正確仍不能倒填。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L825"}
  @I825 @version
  Scenario: I825 歷程寫入步驟一
    Given 歷程寫入步驟一
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 先寫 fact_changes，entity_name 填原表名。ASSERT 初登無前版。其餘指定唯一前版，禁止分叉。登錄時間由資料庫覆寫，actor_ref 應由身分驗證服務提供。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L826"}
  @I826 @version
  Scenario: I826 歷程寫入步驟二
    Given 歷程寫入步驟二
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 同交易寫 change_sources。除初登外至少一份依據，不能晚於異動。內容寫入後禁止補掛。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L827"}
  @I827 @version
  Scenario: I827 歷程寫入步驟三
    Given 歷程寫入步驟三
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 再寫同鍵 h_ 明細。CORRECT 保持原主鍵，REISSUE 用於同一事實換發新鍵，例如已引用的量測改由新評估鍵重發。新一次實際評估應另行 ASSERT。舊列保留外鍵，業務讀取依 BR-79 的 v_projection_status 取 CURRENT。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L828"}
  @I828 @version
  Scenario: I828 歷程寫入步驟四
    Given 歷程寫入步驟四
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 關聯按完整欄位 REVOKE 或 RESTORE，不可覆寫。改掛先撤舊再建新。歷程永不刪除，撤銷僅移除現況投影。已凍結的審理範圍改開替代單元，已分攤收據另發新憑證及分攤，維持舊外鍵。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L829"}
  @I829 @version
  Scenario: I829 歷程寫入步驟五
    Given 歷程寫入步驟五
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 資料庫檢查前版、內容類別、現況規則及完整性。衝突整筆回滾，重新讀取後重試。一般服務禁止建觸發器、停用約束、TRUNCATE 及直接變更投影。觸發深度防誤寫，權限另由部署控管。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1216"}
  @I1216 @exp @award
  Scenario: I1216 純實支
    Given 純實支
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then 每個商品給付規則版本必填 benefit_rules.expense_limited。同幣純實支為真，定額或混合為假。未知須補查，禁止默認。純實支核定不得超過認列費用。跨版本更正須按原條款逐版核對，舊標記無法推知全部歷史。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1217"}
  @I1217 @doc
  Scenario: I1217 文件
    Given 文件
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then requirement_ref 是單元內的請求序號，兩位權利人的同一種文件各有序號。共同需求影響所有採用者，個人需求只影響本人。兩人可同時齊備，同人同時點及共同範圍重送均拒絕。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1218"}
  @I1218 @split
  Scenario: I1218 分配
    Given 分配
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then allocation_decision_id 識別分配，claim_decision_id 引用核賠的 decision_id。首次 INITIAL。核賠鍵改變用 REASSESSMENT。原核賠下未付移轉 TRANSFER、未付失權重分 DISQUALIFICATION 逐筆配對。已付追收用 RECOVERY，其他更正用 CORRECTION。服務核對原因與原件。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1219"}
  @I1219 @settle
  Scenario: I1219 結算
    Given 結算
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then 先配置批次 UUID，在同一交易寫入所有明細，明細對主檔的外鍵延至提交檢查。再用獨立的 INSERT 寫入核准主檔，此時逐行重讀餘額，確認無在途款、分配最新且已封存。空批次、缺主檔或核准後補行均拒絕。之後另發指令，付款再驗最新批次與餘額。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1220"}
  @I1220 @metric @item
  Scenario: I1220 外鍵
    Given 外鍵
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then 移除 8 條已由非空複合鍵保障的直接引用，涉及審理單元、量表觀察、候選手術結果、逐期權利、付款指令行及追收釋放。候選手術一旦指派，須當下符合相同案件與給付項次。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1318"}
  @I1318 @ratio @split
  Scenario: I1318 失權後重分，第 25 條
    Given 失權後重分，第 25 條
    When 檢查順位、比例及尾差、新舊受益權、分期及守恆
    Then 原分甲、乙、丙各 500、300、200 萬，尚未付款。甲失權後乙、丙按 3 比 2 取得 600、400 萬。保留一次核賠及兩次分配。DISQUALIFICATION 沖減甲 500 萬，新增乙 300 萬、丙 200 萬，以移轉明細配對。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1319"}
  @I1319 @transfer @inst
  Scenario: I1319 未領款移轉，第 32 條
    Given 未領款移轉，第 32 條
    When 檢查未領權利移轉、分期存續與停付
    Then 失智保險金原權利 100 萬，已付本人 40 萬。TRANSFER 版保留本人 40 萬，另列身故受益人 60 萬。僅沖減並移轉同一義務未付的 60 萬。移轉 100 萬、跨義務或來源與去向不平應拒絕。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1320"}
  @I1320 @doc @interest
  Scenario: I1320 兩人補件不同日
    Given 兩人補件不同日
    When 檢查各受益人文件及付款期限、起息、停息及重新分段
    Then 共同文件加各自文件，分別建立齊備及付款期限。甲 1 月 5 日齊備，乙 1 月 12 日齊備。乙的補件不得使甲的期限消失。有個別文件要求時不可回退採用共同期限。各分配分別核息。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1321"}
  @I1321 @offset @settle
  Scenario: I1321 同一借款跨兩給付抵銷，第 26 條
    Given 同一借款跨兩給付抵銷，第 26 條
    When 檢查債權順位與未付沖減、結算快照與扣項授權
    Then 本金、利息、欠費各建債權行。欠款 8 萬，第一項抵 5 萬，第二項最多抵 3 萬。每筆 OFFSET 對一筆債權，按生效日切分計息本金。晚到抵銷由服務重提受影響的利息決定。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1322"}
  @I1322 @stay @limit
  Scenario: I1322 跨週年 6 晚
    Given 跨週年 6 晚
    When 檢查住院合併條件與日數、累計、跨年及併發限額
    Then 主理算保留基準日，另按 4 晚及 2 晚建兩個步驟和期間，分別取承保條件。日額 1,000 與 1,500 時合計 7,000。期間越界拒絕，服務核對條文、適用優先序及是否重疊或漏算。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1323"}
  @I1323 @term @award
  Scenario: I1323 增額另起等待期
    Given 增額另起等待期
    When 檢查效期邊界及追溯批改、上限或倍數的條款依據
    Then 此為假設測試。若原件明訂，依不同承保條件和日期分步判斷。未取得依據時不得自動新增等待期。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1324"}
  @I1324 @term @version
  Scenario: I1324 年齡追溯更正，第 31 條
    Given 年齡追溯更正，第 31 條
    When 檢查效期邊界及追溯批改、當時可見性及完整重播
    Then 同一更正原件可跨險種引用。各理算以 run_corrections 留存所涉條件與處理方式。事故後始發現因保險公司錯誤而溢繳保費時，依保費比例調額的示例為 100 萬乘 12,000 除 10,000 得 120 萬。僅退費的條款不得套用同一調額公式。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1325"}
  @I1325 @other @version
  Scenario: I1325 他保通報撤銷
    Given 他保通報撤銷
    When 檢查他保是否實付及沖回、當時可見性及完整重播
    Then 契約查證版本變更仍沿用 external_payment_events。原報 5 萬後更正為零，舊理算維持原值，新理算可明列採用零。拒絕採用當時已被更正的版本、同幣超認及異幣正額無換算憑據。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1356"}
  @I1356 @term
  Scenario: I1356 期間與效力
    Given 期間與效力
    When 依階段逐項審查並核對寫入與驗證
    Then policy_periods 固定週年基準，coverage_periods 記首次、續保及展期。premium_payment_terms 和 contract_value_records 各自追加。理算採用 run_periods、run_contract_values。服務按週年、繳費期及條款指定日期選當時已知版本，處理寬限、等待、復效及閏日。保額批改不重設保單年度

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1357"}
  @I1357 @plan
  Scenario: I1357 計畫與單位
    Given 計畫與單位
    When 依階段逐項審查並核對寫入與驗證
    Then 先建立計畫版本及各範圍標準條件，再以 coverage_plan_selections 連結承保條件和投保單位。scope_code 用計畫內的給付代碼或全計畫代碼。標準值、個別特約及團險單位資格分開。服務依適用條款決定覆蓋順序，相同條件不重複累加。首次選用後不准補寫該版標準條件

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1358"}
  @I1358 @incident @surgery
  Scenario: I1358 時間與場次
    Given 時間與場次
    When 依階段逐項審查並核對寫入與驗證
    Then 只有日期時沿用事故修訂日，知道確切時刻或區間才寫 incident_windows。run_coverage_clocks 存精確判斷時點及契約時區，換算後須等於保障基準日。同日有日內異動且時刻不明時停止自動核定，不猜測午夜。時區使用所在地的 IANA 名稱，日光節約重複時段或跨界區間交人工查證。條款適用及金額仍按契約日取值

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1359"}
  @I1359 @term
  Scenario: I1359 個別效力
    Given 個別效力
    When 依階段逐項審查並核對寫入與驗證
    Then coverage_status 先依已知截止時間篩選，再按當地日期、日內時間及登錄順序取值。整日事件先於當日日內事件。整體停效或終止時禁止核給，整體有效時再套用個別對象異動。未有個別異動者沿用整體狀態。團險仍須另外查加保及成員資格。不可將主約終止直接推定為全體附約終止

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1360"}
  @I1360 @period @assess
  Scenario: I1360 事件及持續資格
    Given 事件及持續資格
    When 依階段逐項審查並核對寫入與驗證
    Then 同一事件可分屬多種判準。先列事故版本，再掛就醫及處置，採用後凍結名單。服務核對同人、同院、病因、場次、部位、側別與時間窗邊界。每段資格連向認定，記中斷與重新起算，重評另建版本。服務逐日檢查資格連續性及屆滿日生存證明

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1361"}
  @I1361 @elect
  Scenario: I1361 選擇與互斥
    Given 選擇與互斥
    When 依階段逐項審查並核對寫入與驗證
    Then 先登錄共同範圍與所有候選單元，再追加選擇、撤回或條款互斥裁定。相同選項可以包含多個給付項目。撤回時選項留空。核給須採有效選擇，其他選項若已有未被改判的核給則擋下。改選先處理原決定及款項。服務驗證代理權、可否改選與候選清單完整性。純互斥且沒有已核給來源時也要建立範圍

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1362"}
  @I1362 @other
  Scenario: I1362 其他保險
    Given 其他保險
    When 依階段逐項審查並核對寫入與驗證
    Then 同一保單依 BR-30 核對前項權利。跨保單、跨公司依 other_insurance_coverages 查證契約及要保時間，同公司可另連承保鍵。已付通報按同一來源逐版追加，撤銷記零。保留憑據及費用分攤。服務確認收據正副本、法定例外、同人同費用、匯率與防重。不得同時扣抵同一筆內部決定與外部通報

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1363"}
  @I1363 @calc @share
  Scenario: I1363 理算依據 與 運算
    Given 理算依據 與 運算
    When 依階段逐項審查並核對寫入與驗證
    Then 採用表按需要連回原版本。coordination_shares 保存順位、分攤及超額退費。calculation_steps 的運算代碼和進位方式由本次規則包解讀，運算元依序指向較早步驟或原始輸入。只把實際入總額的輸出連到理算行，避免中間結果再次計入。服務重算公式、驗證運算元完整及檢查例外

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1364"}
  @I1364 @limit @hold
  Scenario: I1364 限額與保額
    Given 限額與保額
    When 依階段逐項審查並核對寫入與驗證
    Then 尚未申請但已知的應付事由可先預占或保留。每筆保留採最後狀態，釋放或轉正式後不得重啟。轉正式時在同一交易登錄正額異動並將保留歸零。v_limit_availability 可用量為 ceiling 減 used_qty 及 held_qty。服務核對轉正式的金額、事由及帳戶，按規則回溯遲到資料。準備金獨立估列

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1365"}
  @I1365 @restore
  Scenario: I1365 保額異動
    Given 保額異動
    When 依階段逐項審查並核對寫入與驗證
    Then v_coverage_balances 顯示各原約定金額加全部過帳的餘額。歷史查詢須另按生效時間和登錄截止時間篩選異動。理賠耗用連已採用的條件，恢復或調整須附證。更換條件時由服務核對期初餘額及移轉，禁止重複耗用。decision_effects 可在封存前連到因核定而發生的承保效力異動。須待實際給付才終止者，由 實付異動 連到付款行及同一保單的效力事件。退匯後由服務依約追認效力，追加更正事件

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1451"}
  @I1451 @assess
  Scenario: I1451 PROGRESSION，病況加重，例如失能等級變動
    Given PROGRESSION，病況加重，例如失能等級變動
    When 選擇本次應採信的認定版本
    Then 新適用日前可採原認定，同日變動靠作成時點區別

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1452"}
  @I1452 @assess
  Scenario: I1452 REASSESSMENT，定期重評、改善、復發
    Given REASSESSMENT，定期重評、改善、復發
    When 選擇本次應採信的認定版本
    Then 自新適用日起重評，另一次獨立事故使用新事由

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1453"}
  @I1453 @assess @version
  Scenario: I1453 CORRECTION，補件證實原判斷有誤
    Given CORRECTION，補件證實原判斷有誤
    When 選擇本次應採信的認定版本
    Then 更正已知後原判斷退出本次採信，可追溯適用

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1454"}
  @I1454 @assess
  Scenario: I1454 REVOCATION，原結論撤銷
    Given REVOCATION，原結論撤銷
    When 選擇本次應採信的認定版本
    Then 後次使用判準預先登錄的 REVOKED，必須另有有效結果才能核賠，包括不符合的判斷

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1455"}
  @I1455 @assess
  Scenario: I1455 CONFIRMATION，維持原結果
    Given CONFIRMATION，維持原結果
    When 選擇本次應採信的認定版本
    Then 須同一結果，可保留原判斷

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1456"}
  @I1456 @assess
  Scenario: I1456 COMPARISON，比較其他意見
    Given COMPARISON，比較其他意見
    When 選擇本次應採信的認定版本
    Then 保留兩者，服務決定採信理由

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1462"}
  @I1462 @assess @decision
  Scenario: I1462 同一項由 10 萬改為 100 萬
    Given 同一項由 10 萬改為 100 萬
    When 新決定記 100 萬，prior_decision_id 指向原決定，v_decision_delta 算出增額 90 萬
    Then 累計核定本金 100 萬

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1463"}
  @I1463 @prior @decision
  Scenario: I1463 不同項，條款要求差額給付
    Given 不同項，條款要求差額給付
    When 重度項列 100 萬與 −10 萬，引用輕度項的封存決定，重度項核定 90 萬
    Then 累計核定本金 100 萬

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1464"}
  @I1464 @item @decision
  Scenario: I1464 不同項，條款獨立給付
    Given 不同項，條款獨立給付
    When 不設定協調規則，重度項另核 100 萬
    Then 累計核定本金 110 萬

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1465"}
  @I1465 @prior @elect
  Scenario: I1465 不同項，先給付即互斥或終止
    Given 不同項，先給付即互斥或終止
    When 保留前項決定，後項拒賠並說明理由
    Then 累計核定本金 10 萬

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1488"}
  @I1488 @doc @interest
  Scenario: I1488 A 初期癌症，文件齊備日1/05，年率10%，本金100,000
    Given A 初期癌症，文件齊備日1/05，年率10%，本金100,000
    When 依案例的計息規則計算
    Then 期限1/20，起息日1/21

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1489"}
  @I1489 @doc @interest
  Scenario: I1489 C 一次金，文件齊備日1/10，年率5%，本金200,000
    Given C 一次金，文件齊備日1/10，年率5%，本金200,000
    When 依案例的計息規則計算
    Then 期限1/25，起息日1/26

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1495"}
  @I1495 @interest
  Scenario: I1495 A 1/21 至 1/31，10，100,000
    Given A 1/21 至 1/31，10，100,000
    When 依原例年率及日數分段計息
    Then 本段利息 273.9726

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1496"}
  @I1496 @interest @pay
  Scenario: I1496 A 1/31 至 2/02，2，60,000
    Given A 1/31 至 2/02，2，60,000
    When 依原例年率及日數分段計息
    Then 本段利息 32.8767

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1497"}
  @I1497 @interest
  Scenario: I1497 A 2/02 至 2/04，2，停計
    Given A 2/02 至 2/04，2，停計
    When 依原例年率及日數分段計息
    Then 本段利息 0

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1498"}
  @I1498 @interest
  Scenario: I1498 A 2/04 至 2/07，3，60,000
    Given A 2/04 至 2/07，3，60,000
    When 依原例年率及日數分段計息
    Then 本段利息 49.3151

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1499"}
  @I1499 @interest
  Scenario: I1499 C 1/26 至 1/30，4，200,000
    Given C 1/26 至 1/30，4，200,000
    When 依原例年率及日數分段計息
    Then 本段利息 109.5890

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1582"}
  @I1582 @item @surgery
  Scenario: I1582 手術附約 03，第一次手術，S01
    Given 手術附約 03，第一次手術，S01
    When 依契約項次及發生鍵查詢
    Then 核准，按已核金額給付

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1583"}
  @I1583 @item @surgery @doc
  Scenario: I1583 手術附約 03，第二次手術，S02
    Given 手術附約 03，第二次手術，S02
    When 依契約項次及發生鍵查詢
    Then 待補件，核對病歷

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1584"}
  @I1584 @item @surgery @decision
  Scenario: I1584 手術附約 03，第三次手術，S03
    Given 手術附約 03，第三次手術，S03
    When 依契約項次及發生鍵查詢
    Then 部分核准，通知核減理由

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1585"}
  @I1585 @incident @item
  Scenario: I1585 傷害附約 01，整次事故，A01
    Given 傷害附約 01，整次事故，A01
    When 依契約項次及發生鍵查詢
    Then 尚未建立審理單元，建立本次事故的審理單元

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1606"}
  @I1606 @limit @decision
  Scenario: I1606 前年度原占用100,000
    Given 前年度原占用100,000
    When 將用量更正為0
    Then 過帳 −100,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1607"}
  @I1607 @limit @decision
  Scenario: I1607 新年度原占用0
    Given 新年度原占用0
    When 將用量更正為100,000
    Then 過帳 +100,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1619"}
  @I1619 @stay @decision
  Scenario: I1619 B 醫療附約，01，住院日額
    Given B 醫療附約，01，住院日額
    When 依契約項次及發生鍵查詢
    Then 已核定，核准，20,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1620"}
  @I1620 @stay @decision
  Scenario: I1620 B 醫療附約，02，加護病房
    Given B 醫療附約，02，加護病房
    When 依契約項次及發生鍵查詢
    Then 已核定，拒賠，0

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1621"}
  @I1621 @surgery @decision
  Scenario: I1621 B 醫療附約，03，手術
    Given B 醫療附約，03，手術
    When 依契約項次及發生鍵查詢
    Then 已核定，部分核准，30,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1622"}
  @I1622 @doc @item
  Scenario: I1622 B 醫療附約，04，出院療養
    Given B 醫療附約，04，出院療養
    When 依契約項次及發生鍵查詢
    Then 待補件，尚無，—

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1623"}
  @I1623 @review @surgery
  Scenario: I1623 C 傷害附約，01，手術
    Given C 傷害附約，01，手術
    When 依契約項次及發生鍵查詢
    Then 申覆重審，原核准，10,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1624"}
  @I1624 @diagnosis @item
  Scenario: I1624 D 附加條款，01，特定疾病額外給付
    Given D 附加條款，01，特定疾病額外給付
    When 依契約項次及發生鍵查詢
    Then 審查中，尚無，—

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1724"}
  @I1724 @stay @calc
  Scenario: I1724 住院，10 日乘以日額 2,000
    Given 住院，10 日乘以日額 2,000
    When 計算該行增減額
    Then 20,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1725"}
  @I1725 @stay @calc
  Scenario: I1725 加護加成，3 日乘以加成 2,000
    Given 加護加成，3 日乘以加成 2,000
    When 計算該行增減額
    Then 6,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1726"}
  @I1726 @surgery @calc
  Scenario: I1726 手術，按當時手術表
    Given 手術，按當時手術表
    When 計算該行增減額
    Then 30,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1727"}
  @I1727 @ded @calc
  Scenario: I1727 自負額，同次事故扣一次
    Given 自負額，同次事故扣一次
    When 計算該行增減額
    Then −3,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1728"}
  @I1728 @limit @calc
  Scenario: I1728 超限扣減，按已用額及剩餘上限
    Given 超限扣減，按已用額及剩餘上限
    When 計算該行增減額
    Then −5,000

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1736"}
  @I1736 @event
  Scenario: I1736 案件
    Given 案件
    When 測試路徑 受理 → 審查中 → 部分完成 → 結案 → 重啟
    Then 必須阻止 仍有未結審理單元直接結案

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1737"}
  @I1737 @event @decision
  Scenario: I1737 審理單元
    Given 審理單元
    When 測試路徑 待查 → 補件 → 理算 → 核定 → 部分支付 → 結清，或拒賠後申覆重啟
    Then 必須阻止 已拒賠的核定產生給付，豁免義務產生現金期款

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1738"}
  @I1738 @pay
  Scenario: I1738 支付
    Given 支付
    When 測試路徑 建立 → 送出 → 成功，或失敗後重新送出
    Then 必須阻止 重複入帳、失敗後繼續占用、成功後直接刪款

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1762"}
  @I1762 @death @split
  Scenario: I1762 一般身故、宣告死亡、喪葬費用，事件記死亡日，death_findings 逐次登錄通報、證明或宣告及撤銷。宣告所定死亡日與查證時間
    Given 一般身故、宣告死亡、喪葬費用，事件記死亡日，death_findings 逐次登錄通報、證明或宣告及撤銷。宣告所定死亡日與查證時間分開
    When 核對該給付項目的履行方式
    Then 用 decision_deaths 指定採信版本。喪葬若依實支核付，費用證明與限額計算回查理算來源

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1763"}
  @I1763 @incident @death
  Scenario: I1763 意外身故或傷害，受傷和死亡可分兩個日期，incident_links 串聯事件，revision_causes 逐筆記成因
    Given 意外身故或傷害，受傷和死亡可分兩個日期，incident_links 串聯事件，revision_causes 逐筆記成因
    When 核對該給付項目的履行方式
    Then 不同保障分案，decision_causes 分別記各原因是否採信，不能由身故分類直接推定意外責任

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1764"}
  @I1764 @dis @assess
  Scenario: I1764 失能、加重、工作能力喪失，用 functional_findings 逐項記版本化判準、等級或能力結果、生效日及憑據
    Given 失能、加重、工作能力喪失，用 functional_findings 逐項記版本化判準、等級或能力結果、生效日及憑據
    When 核對該給付項目的履行方式
    Then 用 decision_findings 分別指向既往及本次認定，補差額以本次核定為準

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1765"}
  @I1765 @dis @inst
  Scenario: I1765 長期照護、失能扶助，保存起始資格與複評，每次複評可有多項結果
    Given 長期照護、失能扶助，保存起始資格與複評，每次複評可有多項結果
    When 核對該給付項目的履行方式
    Then 每期以 installment_findings 連結實際採用的複評，未達續付條件不可撥款

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1766"}
  @I1766 @due
  Scenario: I1766 滿期、生存、祝壽，用 benefit_due_events 保存條款到期日和受查人。需要生存條件時以 survival_check
    Given 滿期、生存、祝壽，用 benefit_due_events 保存條款到期日和受查人。需要生存條件時以 survival_checks 留證
    When 核對該給付項目的履行方式
    Then 用 decision_survival 鎖定核定時證明，核准後按權利人分配

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1767"}
  @I1767 @due @inst
  Scenario: I1767 年金、分期保險金，一個起領審理單元，benefit_installments 每期一列
    Given 年金、分期保險金，一個起領審理單元，benefit_installments 每期一列
    When 核對該給付項目的履行方式
    Then 保證期與需查生存的期次依條款分開處理。installment_survival 保存當期查核

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1768"}
  @I1768 @waiver
  Scenario: I1768 保費豁免，用 premium_waivers 逐筆記錄免繳的主附約保費項目與期間
    Given 保費豁免，用 premium_waivers 逐筆記錄免繳的主附約保費項目與期間
    When 核對該給付項目的履行方式
    Then 核准後通知保費系統。不建立零元本金、分配或銀行交易

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1769"}
  @I1769 @group @policy
  Scenario: I1769 團險、眷屬保障，用 policy_roles 區別要保單位與成員，member_eligibility 定位個別憑證與適用保障期間
    Given 團險、眷屬保障，用 policy_roles 區別要保單位與成員，member_eligibility 定位個別憑證與適用保障期間
    When 核對該給付項目的履行方式
    Then 與身故、失能等審理單元組合。禁止直接拿團體保單期間取代個人資格

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1770"}
  @I1770 @fund
  Scenario: I1770 投資型保單，用 fund_redemptions 逐筆記成交、評價日、標的、單位及淨額
    Given 投資型保單，用 fund_redemptions 逐筆記成交、評價日、標的、單位及淨額
    When 核對該給付項目的履行方式
    Then 投資部位可與保證給付併存，不能將贖回淨額直接當成總保險金

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1771"}
  @I1771 @diagnosis @stay @surgery @exp
  Scenario: I1771 重大疾病、住院、手術、實支實付，依給付需要選用第 15、16 組資料。重大疾病可只有確診，不要求住院
    Given 重大疾病、住院、手術、實支實付，依給付需要選用第 15、16 組資料。重大疾病可只有確診，不要求住院
    When 核對該給付項目的履行方式
    Then 同一事故可多次住院，病房按期間登錄。按理賠請求項目指定住院及收據費用行

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1772"}
  @I1772 @obj @loss
  Scenario: I1772 車體、火災、財物損害，同一事故下按受損主體及財物分列損失。保單列明標的與他人受損財物分開記錄
    Given 車體、火災、財物損害，同一事故下按受損主體及財物分列損失。保單列明標的與他人受損財物分開記錄
    When 核對該給付項目的履行方式
    Then 按保障核損，再按自負額、限額及條款決定實賠

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1773"}
  @I1773 @liab @loss
  Scenario: I1773 第三人責任、人傷及營業損失，同一事故可同時有法人、自然人、多個受損物及多位責任方
    Given 第三人責任、人傷及營業損失，同一事故可同時有法人、自然人、多個受損物及多位責任方
    When 核對該給付項目的履行方式
    Then 逐項核損並判定責任比例。人傷可引用第 15、16 組醫療資料，純財損不建任何醫療列

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1841"}
  @I1841 @obj @loss
  Scenario: I1841 車體損失
    Given 車體損失
    When 依同一版汽車保單的保障逐項審查並核對子型記錄
    Then 保險標的為車輛 A，子型記錄為PROPERTY，subject_properties.object_id 指向該車

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1842"}
  @I1842 @obj @incident
  Scenario: I1842 具名駕駛傷害
    Given 具名駕駛傷害
    When 依同一版汽車保單的保障逐項審查並核對子型記錄
    Then 保險標的為駕駛 B 本人，子型記錄為PARTY，subject_parties.party_id 直接指向既有主體

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1843"}
  @I1843 @obj @liab
  Scenario: I1843 第三人責任
    Given 第三人責任
    When 依同一版汽車保單的保障逐項審查並核對子型記錄
    Then 保險標的為公司 C 就指定車輛使用所負的法律責任，子型記錄為LIABILITY，subject_liabilities 指定 C 與責任範圍

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1844"}
  @I1844 @obj @group
  Scenario: I1844 乘客傷害
    Given 乘客傷害
    When 依同一版汽車保單的保障逐項審查並核對子型記錄
    Then 保險標的為符合該車乘客資格條款的人，子型記錄為GROUP，subject_groups.rule_ref 指向完整條件版本

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14107"}
  @I14107 @plan @ded @limit
  Scenario: I14107 全鑫附表一，計畫一改二
    Given 全鑫附表一，計畫一改二
    When 套用所引條款核算並回查依據
    Then 住院醫療限額仍為 30 萬，自負額由 10 萬改為 20 萬，年度總額由 75 萬改為 50 萬。變更前理算仍連原計畫。核對計畫版本、單位和年度帳戶

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14108"}
  @I14108 @term @group
  Scenario: I14108 全鑫第十六條，同一附約下子女達終止條件，配偶仍有效
    Given 全鑫第十六條，同一附約下子女達終止條件，配偶仍有效
    When 套用所引條款核算並回查依據
    Then 只變更該子女的效力。子女保險年齡達 23 歲時配偶仍可有效。另測主約終止後依條款延續的附約，不可整批關閉

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14109"}
  @I14109 @term
  Scenario: I14109 全鑫第十六條，當地中午收到終止通知
    Given 全鑫第十六條，當地中午收到終止通知
    When 套用所引條款核算並回查依據
    Then 假設當時立即終止。上午九時效力有效，下午三時失效，只有當日日期時待查

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14110"}
  @I14110 @term @award @calc
  Scenario: I14110 憶心相守第十四、十五條，中重度免責期屆滿在第二年度，保額 100 萬
    Given 憶心相守第十四、十五條，中重度免責期屆滿在第二年度，保額 100 萬
    When 套用所引條款核算並回查依據
    Then 繳費期間內 100 萬，繳費期滿後 105 萬。首年度按年繳保險費總和的 1.02 倍計算。增額日不改週年

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14111"}
  @I14111 @stay @period
  Scenario: I14111 全鑫第十一條，同病同院，住院 1/1 至 1/5、1/15 至 1/20、2/10 至 2/15
    Given 全鑫第十一條，同病同院，住院 1/1 至 1/5、1/15 至 1/20、2/10 至 2/15
    When 套用所引條款核算並回查依據
    Then 14 日條件下前兩段合併。另按 綜合住院第二十條 的 90 日條件測試三段合併。該附約 第二條 另有 14 日事故定義，兩種目的分開送審，不預設優先順序

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14112"}
  @I14112 @elect @stay
  Scenario: I14112 綜合住院第十三條，選日額後同事故送審實支項目
    Given 綜合住院第十三條，選日額後同事故送審實支項目
    When 套用所引條款核算並回查依據
    Then 同一範圍只容許所選選項核給。兩案並行時重試後重讀，不能同時成立。超過 30 日部分另按條文加倍，入出院日都算，32 天對應 34 個日額

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14113"}
  @I14113 @surgery @limit
  Scenario: I14113 全鑫第九條，同次左膝手術及處置，另有右膝處置
    Given 全鑫第九條，同次左膝手術及處置，另有右膝處置
    When 套用所引條款核算並回查依據
    Then 左膝兩項互斥。右膝另查適用條件，不因同日一併排除。門診手術每保單年度最多六次，另占帳戶

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14114"}
  @I14114 @exp @other @ded
  Scenario: I14114 全鑫第八條，假設符合健保及其他給付要件，支出 28 萬、自負額 10 萬、他保 15 萬、限額 30 萬
    Given 全鑫第八條，假設符合健保及其他給付要件，支出 28 萬、自負額 10 萬、他保 15 萬、限額 30 萬
    When 套用所引條款核算並回查依據
    Then 先依第十二條確認除外及例外。若除外成立則 0，資格未明待查。僅在可給付且他保屬扣抵範圍時，公式 min(28−max(10,15),30−10) 得 13 萬。撤銷版及未附證明的通報不得作正額來源

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14115"}
  @I14115 @hold @limit
  Scenario: I14115 全鑫第十二條，年限 75 萬，已付 50 萬、已核未付 10 萬、已知應付未申請 8 萬
    Given 全鑫第十二條，年限 75 萬，已付 50 萬、已核未付 10 萬、已知應付未申請 8 萬
    When 套用所引條款核算並回查依據
    Then 同帳戶正式占用 60 萬、保留 8 萬，可用 7 萬。轉正後正式占用 68 萬、保留零，不重扣

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14116"}
  @I14116 @dis @due @assess
  Scenario: I14116 憶心相守第二條，輕度已核，後續中重度須持續 90 日
    Given 憶心相守第二條，輕度已核，後續中重度須持續 90 日
    When 套用所引條款核算並回查依據
    Then 分別作成要件認定，記中斷與重算，屆滿另核生存。依第十五條給付後才處理契約終止，不自動扣除輕度給付

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14117"}
  @I14117 @share @limit
  Scenario: I14117 憶心相守第十六條，示例上限 70 萬，先順位 30 萬，後兩筆 60 萬、40 萬同順位
    Given 憶心相守第十六條，示例上限 70 萬，先順位 30 萬，後兩筆 60 萬、40 萬同順位
    When 套用所引條款核算並回查依據
    Then 依要保時間排序，餘額 40 萬分攤 24 萬與 16 萬。無法區分先後須保留證據，超額退費另記。示例金額不代表法定上限

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14118"}
  @I14118 @period @loss
  Scenario: I14118 地震第二條，以首震為假設起點，另有第 71、74 小時餘震
    Given 地震第二條，以首震為假設起點，另有第 71、74 小時餘震
    When 套用所引條款核算並回查依據
    Then 依條款指定時間窗分組，前者納入、後者另組。無精確時間不得逕判

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14119"}
  @I14119 @loss @ded @calc
  Scenario: I14119 地震第二條，核損 200 萬，保險價值 1,000 萬，保額 600 萬，自負額 20 萬
    Given 地震第二條，核損 200 萬，保險價值 1,000 萬，保額 600 萬，自負額 20 萬
    When 套用所引條款核算並回查依據
    Then 先乘 0.6 再減 20 萬得 100 萬。反序得 108 萬應拒絕，服務重算後按步驟查核

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14120"}
  @I14120 @restore @loss
  Scenario: I14120 商業火災第三十一條，原保額 1,000 萬，耗用 300 萬、200 萬
    Given 商業火災第三十一條，原保額 1,000 萬，耗用 300 萬、200 萬
    When 套用所引條款核算並回查依據
    Then 剩餘 500 萬，查明修復及補費後復額 500 萬回到 1,000 萬。若耗盡則依約處理終止

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14121"}
  @I14121 @mort @split
  Scenario: I14121 抵押權第一至三條，理賠 800 萬，未償抵押債務 500 萬
    Given 抵押權第一至三條，理賠 800 萬，未償抵押債務 500 萬
    When 套用所引條款核算並回查依據
    Then 擔保權及清償順位 先分配 500 萬予抵押權人，其餘 300 萬予被保險人。服務核對順位及代理權，資料庫核對標的、未償上限與債權人核定金額

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14127"}
  @I14127 @policy @term
  Scenario: I14127 同一保單下主約 300 萬、癌症附約 100 萬、住院附約日額 2,000
    Given 同一保單下主約 300 萬、癌症附約 100 萬、住院附約日額 2,000
    When 檢查不同保障及項次的適用性、效期邊界及追溯批改
    Then 一張保單、三筆承保項目。批改其中一項時其餘項目的鍵與理算歷程不動

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14128"}
  @I14128 @policy @term
  Scenario: I14128 同一附約兩條款各約定 100 萬與 30 萬，後者 7 月 1 日到期
    Given 同一附約兩條款各約定 100 萬與 30 萬，後者 7 月 1 日到期
    When 檢查不同保障及項次的適用性、效期邊界及追溯批改
    Then 按不同條款鍵分開取值。7 月 1 日起後者不得核給，前者仍有效

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14129"}
  @I14129 @term @diagnosis
  Scenario: I14129 12 月 20 日確診，翌年 1 月 1 日保額調高至 150 萬，2 月才更正同次確診為重度
    Given 12 月 20 日確診，翌年 1 月 1 日保額調高至 150 萬，2 月才更正同次確診為重度
    When 檢查效期邊界及追溯批改、診斷與各條款認定分離
    Then 依確診日計算時仍取 100 萬。若原核 10 萬且條款全額給付，同項改判增額 90 萬。若為另次加重且契約准用增額後保額，改查加重日並另核等待期

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14130"}
  @I14130 @term @version
  Scenario: I14130 1 月生效的批改於 3 月才登錄
    Given 1 月生效的批改於 3 月才登錄
    When 檢查效期邊界及追溯批改、當時可見性及完整重播
    Then 2 月已知資料的核定維持原引用，3 月重算使用補登條件。漏引或錯引其他保單的條件時拒絕核定

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14131"}
  @I14131 @group @term
  Scenario: I14131 同一成員與另一成員分別約定日額 2,000 及 3,000
    Given 同一成員與另一成員分別約定日額 2,000 及 3,000
    When 檢查個別成員資格與權益、效期邊界及追溯批改
    Then 各理算只取得對應成員與共用條件，禁止引用其他成員的個別條件

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14132"}
  @I14132 @policy
  Scenario: I14132 同一保單號碼重複建檔、相同商品重複投保
    Given 同一保單號碼重複建檔、相同商品重複投保
    When 檢查不同保障及項次的適用性
    Then 第一種由唯一鍵拒絕，第二種以不同承保項次識別。跨保單依附及直接使用同保單扣抵表均拒絕，另走他保查證

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14133"}
  @I14133 @policy @term
  Scenario: I14133 條文改版但保額不變，或附約停效後復效
    Given 條文改版但保額不變，或附約停效後復效
    When 檢查不同保障及項次的適用性、效期邊界及追溯批改
    Then 改版沿用原金額，追加條款適用紀錄和對應規則，核給禁止混用舊規則。停效期間不得核給，復效後分別核對條文、條件及效力

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14139"}
  @I14139 @assess @diagnosis
  Scenario: I14139 1 月 5 日確診，1 月 8 日判輕度，2 月 1 日更正為自 1 月 5 日起重度
    Given 1 月 5 日確診，1 月 8 日判輕度，2 月 1 日更正為自 1 月 5 日起重度
    When 檢查同日多次認定、差額及採用版、診斷與各條款認定分離
    Then 1 月底的理算仍追到輕度。2 月知悉後重算同一基準日只准採重度為本次，確診紀錄仍一份

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14140"}
  @I14140 @assess @diagnosis
  Scenario: I14140 同樣日期，改為 2 月 1 日才加重
    Given 同樣日期，改為 2 月 1 日才加重
    When 檢查同日多次認定、差額及採用版、診斷與各條款認定分離
    Then 2 月知悉後重看 1 月仍可採輕度。2 月起採重度，輕度可作前次依據

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14141"}
  @I14141 @assess @diagnosis
  Scenario: I14141 同日同時兩份不同意見，另有一附約不符
    Given 同日同時兩份不同意見，另有一附約不符
    When 檢查同日多次認定、差額及採用版、診斷與各條款認定分離
    Then 同標的可存兩筆，同一理算禁止兩筆 CURRENT。另一附約獨立拒賠

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14142"}
  @I14142 @assess @dis
  Scenario: I14142 同一失能判準左右肢分評，左肢加重，右肢不變
    Given 同一失能判準左右肢分評，左肢加重，右肢不變
    When 檢查同日多次認定、差額及採用版、失能程度、持續期間及復工
    Then 兩個標的各一筆本次，左肢可帶前次，漏掉右肢或混入其他單元均拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14143"}
  @I14143 @dis @inst
  Scenario: I14143 長照重評改善後再次符合
    Given 長照重評改善後再次符合
    When 檢查失能程度、持續期間及復工、分期存續與停付
    Then 三次重評各有適用日，期款須回查該期資格，不能以最後狀態覆寫前期

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14144"}
  @I14144 @prior @assess
  Scenario: I14144 輕度項已核 10 萬，重度項扣前 100 萬
    Given 輕度項已核 10 萬，重度項扣前 100 萬
    When 檢查跨項扣減、先賠互斥、同日多次認定、差額及採用版
    Then 差額模式漏引來源、重複扣抵、引用未封存決定或負額行不符均拒絕。重度項再改為扣前 120 萬時新權利 110 萬，較原 90 萬增額 20 萬

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14151"}
  @I14151 @id
  Scenario: I14151 主體與證件
    Given 主體與證件
    When 檢查重號及人工歸戶
    Then PERSON 必須有 persons 列，ORG 禁止有此列。證號以同一制度的正規化規則寫入，保留前導零。自然人無證件也能建戶

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14152"}
  @I14152 @id
  Scenario: I14152 同號歸戶
    Given 同號歸戶
    When 檢查重號及人工歸戶
    Then 查同制度、號碼和主體類別的所有候選。自然人須獨立比對生日及性別，缺漏、未知、衝突、多候選均不得自動併戶。組織依登記證據覆核，不比生日或性別。即使完全相符也只作候選

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14153"}
  @I14153 @id
  Scenario: I14153 人工覆核
    Given 人工覆核
    When 檢查重號及人工歸戶
    Then 未裁定沒有覆核列，拒絕時裁定列的主體為空。核准時確認類別相符，並在同一交易確認或建立證件關係。新建前對同制度同號範圍序列化並重查，禁止用全域唯一限制排除歷史同號者。改判新增覆核列，採最新時間

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14154"}
  @I14154 @item @policy
  Scenario: I14154 一件申請三項給付
    Given 一件申請三項給付
    When 檢查漏審及錯派、不同保障及項次的適用性
    Then 送件一列、項目三列。完成收件時至少一項，送審前確認申請人。事故型須有事件與申請，依約到期型可免申請但須有到期事實。確認當事人符合承保項目。不同事故需分別審理時分開建立項目，避免聯集後誤配

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14155"}
  @I14155 @death
  Scenario: I14155 單純身故
    Given 單純身故
    When 檢查死亡版本、證據時序及近因採信
    Then 只有身故分類也可受理，不產生任何醫療列。身故日與先前受傷日不同時分列事件。分類本身不能證明死亡已核實

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14156"}
  @I14156 @stay @incident
  Scenario: I14156 同一事故兩次住院
    Given 同一事故兩次住院
    When 檢查住院合併條件與日數、採用哪一版事故及多因
    Then 住院兩列。3 月 1 日至 5 日及 10 日至 12 日按過夜數是四晚加兩晚。不可用最早和最晚日期相減。只申請第二次時只連第二列，住院及所採分攤須符合該項已連結的事故

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14157"}
  @I14157 @stay @metric
  Scenario: I14157 病房與評估
    Given 病房與評估
    When 檢查住院合併條件與日數、量表門檻與單位
    Then 病房段採起含迄不含，在院所時區核對住院範圍，禁止重疊或多段未結束。僅有日期不捏造時間。病房類別與巴氏量表 BARTHEL、版次及 TOTAL 指標均為資料值。若原件記 85 分則結果寫 85，未施測不建列。只從分項算出的總分不另存

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14158"}
  @I14158 @split @decision
  Scenario: I14158 核定與分配
    Given 核定與分配
    When 檢查新舊受益權、分期及守恆、覆核分權與逐項准駁
    Then 核定前確認保障、受益人和證據。核定歷程取最新裁定，拒賠不得分配。分配限同次核定有權者，完成時各期本金合計須分別等於該期核定額。已支付後改判須先在結算系統處理差額及舊款，不能將各版核定相加

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14159"}
  @I14159 @pay @reserve
  Scenario: I14159 支付與準備金
    Given 支付與準備金
    When 檢查預占、超付及重送、準備金授權及整批回報
    Then 每筆分配未付額為本金加有號加減款合計，再減扣除退匯後的已沖銷額。分別按分配鍵彙總後再連接，避免兩筆扣款與三次支付變成六列。不得超付，代理收款需查授權。同幣別核對支付總額，跨幣依外部換匯憑據核對。準備金經 claim_reserve_lines 依審理單元、分類與截止日加總異動

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14183"}
  @I14183 @obj @policy
  Scenario: I14183 同一車輛列於車體與竊盜保障
    Given 同一車輛列於車體與竊盜保障
    When 檢查保障與標的一致、不同保障及項次的適用性
    Then 一個 PROPERTY 標的，兩列保障對應。相同對應重複寫入由主鍵拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14184"}
  @I14184 @obj @policy
  Scenario: I14184 用車體保障搭配只有駕駛保障才承保的 B
    Given 用車體保障搭配只有駕駛保障才承保的 B
    When 檢查保障與標的一致、不同保障及項次的適用性
    Then 即使兩者各自存在，審理單元複合外鍵仍拒絕這個配對

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14185"}
  @I14185 @policy @item
  Scenario: I14185 案件屬甲保單，所選保障屬乙保單
    Given 案件屬甲保單，所選保障屬乙保單
    When 檢查不同保障及項次的適用性、漏審及錯派
    Then 審理單元觸發器拒絕。既有案件或保障不可直接改掛保單

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14186"}
  @I14186 @obj
  Scenario: I14186 PARTY 主表沒有子型、填成財物或同時存在兩種子型
    Given PARTY 主表沒有子型、填成財物或同時存在兩種子型
    When 檢查保障與標的一致
    Then 延後約束觸發器在交易提交時拒絕。主表與相符子型須同交易新增，不可分開自動提交

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14187"}
  @I14187 @obj @incident
  Scenario: I14187 未具名乘客申請
    Given 未具名乘客申請
    When 檢查保障與標的一致、採用哪一版事故及多因
    Then 服務在核定前查核規則版本、成員身分、乘車證明及事件。無資格不得核給，不能另建假承保關係

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14188"}
  @I14188 @item
  Scenario: I14188 尚未辨識適用保障
    Given 尚未辨識適用保障
    When 檢查漏審及錯派
    Then 保留原理賠請求項目待分案，不建立虛構審理單元。完全無對應保障的收件退件流程由受理端處理

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14206"}
  @I14206 @death @ratio
  Scenario: I14206 意外身故，兩名受益人
    Given 意外身故，兩名受益人
    When 檢查死亡版本、證據時序及近因採信、順位、比例及尾差
    Then 先傷後亡登錄兩事件，禁止反向成環或連結不同人。同一身故可申請一般、意外兩項，分別核定。核給時查證限 CERTIFIED 或 DECLARED，須與申請同人同事件且未撤銷。若一期核給 100 萬，兩名有權者分 60 萬及 40 萬，失格或放棄者不可分得本金。代領人只記在實際支付

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14207"}
  @I14207 @dis @prior
  Scenario: I14207 失能加重補差額
    Given 失能加重補差額
    When 檢查失能程度、持續期間及復工、跨項扣減、先賠互斥
    Then 原判及本次各建一筆認定，本次裁定連 PRIOR、CURRENT，核對同人、時間及適用標準。若依條款本次權利總額 50 萬，已核付 30 萬，本版權利記 50 萬，本次新增期款 20 萬。不得把舊判與新權利總額直接相加

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14208"}
  @I14208 @due @inst
  Scenario: I14208 滿期、生存及年金
    Given 滿期、生存及年金
    When 檢查無事故到期及生存認定、分期存續與停付
    Then 可由保單、案件、審理單元、到期基準直接起案。應查生存時，證明須指向條款指定者及適用日期，結果為 ALIVE。一次金只建一期。年金逐期核對保證期及生存條件，查核缺漏時阻止該期撥款，先前已付期不受影響

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14209"}
  @I14209 @waiver
  Scenario: I14209 純豁免
    Given 純豁免
    When 檢查豁免期間與非現金履行
    Then 核准時至少一段免繳，期間起含迄不含。同一裁定同一保費項目不得重疊。不得新增應付期次、分配或撥款。同時申請失能金時另開現金審理單元

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14210"}
  @I14210 @group @fund @dis
  Scenario: I14210 團體投資型失能給付
    Given 團體投資型失能給付
    When 檢查個別成員資格與權益、淨值與贖回核對、失能程度、持續期間及復工
    Then 用成員期間檢查事發日，核對贖回成交及給付依據。成員退保生效日當天不在保障區間。成交金額與核定金額的差額要能由條款及理算依據解釋

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14220"}
  @I14220 @item @policy
  Scenario: I14220 同案受理一次，按第 1 節列出六項，只立五筆
    Given 同案受理一次，按第 1 節列出六項，只立五筆
    When 檢查漏審及錯派、不同保障及項次的適用性
    Then 剩一筆出現在 v_unreviewed_benefits，整案不得結清。補立後六項可分別給付、拒賠、部分核准、補件及申覆

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14221"}
  @I14221 @item @surgery
  Scenario: I14221 同種類手術分屬兩個附約，另有加倍條款
    Given 同種類手術分屬兩個附約，另有加倍條款
    When 檢查漏審及錯派、同場同部位與限次
    Then 兩個項次獨立，修改條款不重複開款。跨保單依附、跨標的或未投保項次均拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14222"}
  @I14222 @term @incident
  Scenario: I14222 事故時停效、申請時已復效
    Given 事故時停效、申請時已復效
    When 檢查效期邊界及追溯批改、採用哪一版事故及多因
    Then 基準日仍在停效期不得核給。服務再檢查等待期、追溯更正及條款優先順序

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14223"}
  @I14223 @item @stay
  Scenario: I14223 申請時只知道住院或查無投保
    Given 申請時只知道住院或查無投保
    When 檢查漏審及錯派、住院合併條件與日數
    Then 允許分類空白。未承保以有理由的負向比對完成，待查或命中未分案禁止結清

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14224"}
  @I14224 @id @group
  Scenario: I14224 同號兩人或團員已離職
    Given 同號兩人或團員已離職
    When 檢查重號及人工歸戶、個別成員資格與權益
    Then 身分查證以原申報及覆核時間追溯，服務比對本人。無資格有負向證據可拒賠，缺依據不得核定

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14225"}
  @I14225 @incident @version
  Scenario: I14225 一事故兩原因、三份證據，重審取得第四份
    Given 一事故兩原因、三份證據，重審取得第四份
    When 檢查採用哪一版事故及多因、當時可見性及完整重播
    Then 使用新認定與新核定。原理算、已用事故版本及封存裁定不得補掛

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14226"}
  @I14226 @exp @med
  Scenario: I14226 一行 3,000 分屬兩住院 1,200 與 1,800
    Given 一行 3,000 分屬兩住院 1,200 與 1,800
    When 檢查原始支出、合法性及同池重複、就醫實際配對與混合分類
    Then 跨次分攤不得超額。同一實支池兩項合用第一段 800 加 500 拒絕。定額給付另算

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14227"}
  @I14227 @rule @decision
  Scenario: I14227 日額審理單元套手術規則，或理算 6 萬直接核 10 萬
    Given 日額審理單元套手術規則，或理算 6 萬直接核 10 萬
    When 檢查規則語意與輸出、覆核分權與逐項准駁
    Then 前者拒絕未授權規則，後者需具依據調整及重新覆核。服務驗證授權額及規則摘要

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14228"}
  @I14228 @limit
  Scenario: I14228 共用上限 30 萬，兩案同時各核 20 萬
    Given 共用上限 30 萬，兩案同時各核 20 萬
    When 檢查累計、跨年及併發限額
    Then NET 登零拒絕。各登 20 萬至多一案提交。RULE 以已凍結的規則結果比對

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14229"}
  @I14229 @offset @decision
  Scenario: I14229 尚未支付 10 萬改判 6 萬
    Given 尚未支付 10 萬改判 6 萬
    When 檢查債權順位與未付沖減、覆核分權與逐項准駁
    Then 應沖減 4 萬，不得用虛構追收代替。若已付 8 萬，沖減 2 萬及追收 2 萬。實收超過應收拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14230"}
  @I14230 @ratio @split
  Scenario: I14230 總額 100 萬不變，兩人各 50 萬改為 30 萬與 70 萬
    Given 總額 100 萬不變，兩人各 50 萬改為 30 萬與 70 萬
    When 檢查順位、比例及尾差、新舊受益權、分期及守恆
    Then A 的沖減或追收 20 萬，B 新增分配 20 萬。只記零總差額而未分別處理拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14231"}
  @I14231 @pay
  Scenario: I14231 分配 10 萬同時發出不同鍵各 8 萬
    Given 分配 10 萬同時發出不同鍵各 8 萬
    When 檢查預占、超付及重送
    Then 最多一筆提交，餘額 2 萬。失敗可重付。實付與在途不可重扣，未授權的代領拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14232"}
  @I14232 @dis @inst
  Scenario: I14232 4 月部分復工、7 月停付、9 月恢復
    Given 4 月部分復工、7 月停付、9 月恢復
    When 檢查失能程度、持續期間及復工、分期存續與停付
    Then 七月歸屬期款拒絕，六月歸屬七月支付可接受。未按規定建期間由服務攔截

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14233"}
  @I14233 @reserve
  Scenario: I14233 同日兩筆準備金互沖、改寫案件幣別、封存後追加採信
    Given 同日兩筆準備金互沖、改寫案件幣別、封存後追加採信
    When 檢查準備金授權及整批回報
    Then 拒絕。尚有準備金、未結調查、漏審、待付或在途金額不得最終結案

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14234"}
  @I14234 @review @decision
  Scenario: I14234 原理賠決定被申覆
    Given 原理賠決定被申覆
    When 檢查申覆與送達責任、覆核分權與逐項准駁
    Then 重開已結案件與審理單元後再立案，申覆須指向同一審理單元的原理賠決定，缺終結結果不得結清

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14242"}
  @I14242 @item @surgery
  Scenario: I14242 同一項次三次手術只認領兩次，或兩位求償人只處理一位
    Given 同一項次三次手術只認領兩次，或兩位求償人只處理一位
    When 檢查漏審及錯派、同場同部位與限次
    Then 未認領鍵仍在待辦，不能結案。相同鍵重送不得重複建立審理單元。服務檢查來源清單沒有缺列

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14243"}
  @I14243 @item @event
  Scenario: I14243 同一份送件 A、B、C 只分派 A、B
    Given 同一份送件 A、B、C 只分派 A、B
    When 檢查漏審及錯派、事件時序與結案條件
    Then C 在未分派清單。分派 C 後若未比對，目的案仍不得結案。移轉須有目的案分派

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14244"}
  @I14244 @term @rule
  Scenario: I14244 加倍條款已終止，但嘗試採用含該條款的規則包
    Given 加倍條款已終止，但嘗試採用含該條款的規則包
    When 檢查效期邊界及追溯批改、規則語意與輸出
    Then 採用無效條款或漏列修改判斷均拒絕。服務驗證有效條款之間的優先序

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14245"}
  @I14245 @term @surgery @group
  Scenario: I14245 事故、手術、團險資格各有不同日期
    Given 事故、手術、團險資格各有不同日期
    When 檢查效期邊界及追溯批改、同場同部位與限次、個別成員資格與權益
    Then 分別查核效力、名冊與規則，同一用途不得重複 COVERAGE 或 GROUP

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14246"}
  @I14246 @limit @family
  Scenario: I14246 同方案 A、B 每人各 30 萬，另共用家庭 50 萬
    Given 同方案 A、B 每人各 30 萬，另共用家庭 50 萬
    When 檢查累計、跨年及併發限額、家庭或團體成員有效期
    Then A 不得扣 B 的額度。各用 26 萬時家庭上限應攔下第二筆

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14247"}
  @I14247 @limit @stay
  Scenario: I14247 跨年改判總額不變，或同次住院跨兩年度
    Given 跨年改判總額不變，或同次住院跨兩年度
    When 檢查累計、跨年及併發限額、住院合併條件與日數
    Then 舊期釋放、新期占用逐帳戶驗證。跨兩期各 4 晚及 2 晚合計 6 晚，RULE 依原件核對

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14248"}
  @I14248 @exp @med @item
  Scenario: I14248 同一收據拆成不同池、跨人、跨事故或未經申請
    Given 同一收據拆成不同池、跨人、跨事故或未經申請
    When 檢查原始支出、合法性及同池重複、就醫實際配對與混合分類、漏審及錯派
    Then 理算行無自由輸入池鍵，改由契約給付決定。無對應申請即拒絕。醫療分攤另查就醫者及事故

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14249"}
  @I14249 @settle @decision
  Scenario: I14249 核給 10 萬，試加 50 萬無授權款
    Given 核給 10 萬，試加 50 萬無授權款
    When 檢查結算快照與扣項授權、覆核分權與逐項准駁
    Then 拒絕。跨幣少匯、重用授權、負準備金及缺必要關卡亦拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14250"}
  @I14250 @recover @split
  Scenario: I14250 前後同一人均 10 萬，另建 5 萬補付及 5 萬追收
    Given 前後同一人均 10 萬，另建 5 萬補付及 5 萬追收
    When 檢查追回與更正區別、新舊受益權、分期及守恆
    Then 即使淨差為零仍拒絕。兩個不同受益人依法重分配另按各自差額核對

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14251"}
  @I14251 @inst @dis
  Scenario: I14251 先建全年期款，七月復工後申請支付七月舊期款
    Given 先建全年期款，七月復工後申請支付七月舊期款
    When 檢查分期存續與停付、失能程度、持續期間及復工
    Then 最新停付期或人工暫停時拒絕預占與實付。六月已取得權利仍依歸屬日判斷

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14252"}
  @I14252 @version @impact
  Scenario: I14252 查證資料後改、原始憑據逾期、承辦自行核決
    Given 查證資料後改、原始憑據逾期、承辦自行核決
    When 檢查當時可見性及完整重播、遲到資料與未曾採用的關聯
    Then 以封存事實包還原。新理算不得引用未來證據，缺來源、最後關卡未通過或自己授權均拒絕

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14253"}
  @I14253 @review @decision
  Scenario: I14253 申覆改判卻僅有舊核定、欠通知或豁免未執行
    Given 申覆改判卻僅有舊核定、欠通知或豁免未執行
    When 檢查申覆與送達責任、覆核分權與逐項准駁
    Then 缺新裁定、審查證據、通知或豁免執行證明時不可最終結案。維持原判則可用 UPHELD

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L14254"}
  @I14254 @incident @due
  Scenario: I14254 僅有理算金額而無事故或到期基礎
    Given 僅有理算金額而無事故或到期基礎
    When 檢查採用哪一版事故及多因、無事故到期及生存認定
    Then 拒絕核定。無事故的生存期滿案件使用契約到期事實

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L40"}
  @L40 @exp @limit
  Scenario: L40 停用醫療，喪葬費一行 30,000，兩項申請共用
    Given 停用醫療，喪葬費一行 30,000，兩項申請共用
    When 檢查原始支出、合法性及同池重複、累計、跨年及併發限額
    Then 可以逐項認列。同池 20,000 加 15,000 超額，應拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L41"}
  @L41 @exp @med
  Scenario: L41 一行 8,000 分兩段住院 5,000 與 3,000
    Given 一行 8,000 分兩段住院 5,000 與 3,000
    When 檢查原始支出、合法性及同池重複、就醫實際配對與混合分類
    Then 各段獨立。第二段認列 3,001 應拒絕。就醫關聯未齊時禁止核付要求該關聯的商品

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L42"}
  @L42 @exp @proof
  Scenario: L42 一張單附發票和付款證明
    Given 一張單附發票和付款證明
    When 檢查原始支出、合法性及同池重複、原件真偽及正本資格
    Then 來源兩列、費用一行。憑證版本缺採用證據時拒絕封存

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L43"}
  @L43 @exp @item
  Scenario: L43 非醫療費用套用另一案件的申請行
    Given 非醫療費用套用另一案件的申請行
    When 檢查原始支出、合法性及同池重複、漏審及錯派
    Then 審理單元與申請行不符，拒絕封存

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L44"}
  @L44 @exp @impact @version
  Scenario: L44 更正原行後查舊決定
    Given 更正原行後查舊決定
    When 檢查原始支出、合法性及同池重複、遲到資料與未曾採用的關聯、當時可見性及完整重播
    Then 採用原版本，另列出需重審的單元，保留原決定及支付歷程

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L101"}
  @L101 @recipient @death
  Scenario: L101 未成年受益人甲應領身故 60 萬、意外身故 120 萬，皆由監護人乙代領，尚未請款
    Given 未成年受益人甲應領身故 60 萬、意外身故 120 萬，皆由監護人乙代領，尚未請款
    When 檢查代理憑證、改派及未付額、死亡版本、證據時序及近因採信
    Then 乙查到兩個給付項目共 180 萬，甲仍為兩項受益人。無監護憑證拒絕封存

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L102"}
  @L102 @recipient @pay
  Scenario: L102 同一分配 60 萬由乙領 40 萬、丙領 20 萬
    Given 同一分配 60 萬由乙領 40 萬、丙領 20 萬
    When 檢查代理憑證、改派及未付額、預占、超付及重送
    Then 乙請款 41 萬拒絕，即使整筆仍有 60 萬。兩人各依自己的受領鍵分單

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L103"}
  @L103 @recipient @pay @version
  Scenario: L103 乙已實付 15 萬後，由丁接手乙的剩餘權限
    Given 乙已實付 15 萬後，由丁接手乙的剩餘權限
    When 檢查代理憑證、改派及未付額、預占、超付及重送、當時可見性及完整重播
    Then 新版分配丁 25 萬、丙 20 萬。乙原實付仍指向舊版，舊鍵新請款拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L104"}
  @L104 @recipient @pay
  Scenario: L104 乙有 5 萬在途或同時兩人變更收款安排
    Given 乙有 5 萬在途或同時兩人變更收款安排
    When 檢查代理憑證、改派及未付額、預占、超付及重送
    Then 先處理在途結果。兩筆換版只能有一個直接後繼。衝突後重讀與重試

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L105"}
  @L105 @recipient @interest
  Scenario: L105 本金 60 萬、利息 3,000，將全部填入本金
    Given 本金 60 萬、利息 3,000，將全部填入本金
    When 檢查代理憑證、改派及未付額、起息、停息及重新分段
    Then 本息分別守恆，拒絕。部分付款或退匯按原受領鍵重算

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L106"}
  @L106 @recipient @request @joint
  Scenario: L106 同一人同時受領兩位受益人的給付
    Given 同一人同時受領兩位受益人的給付
    When 檢查代理憑證、改派及未付額、兩庫送達、回報順序與冪等、聯名收款防止重計
    Then 可合併請款，依受領鍵回查不同分配與受益人。僅聯名具名不得重複計額

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L118"}
  @L118 @award
  Scenario: L118 BR-75 商品給付
    Given BR-75 商品給付
    When 核對第 1 階段寫入前提
    Then 每一 benefit_rules 版本發布前建立 award_requirements，採信要求、上限形式及條款依據隨規則版凍結。變更另建規則版本

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L119"}
  @L119 @event
  Scenario: L119 BR-77 收件及審理
    Given BR-77 收件及審理
    When 核對第 2 階段寫入前提
    Then 先建案，案件第一事件 RECEIVED。建立審理單元後第一事件 OPENED。時間不得晚於理算、決定、分配。未結案仍可登錄其他中間狀態，結案與重開沿用既有檢查

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L120"}
  @L120 @death
  Scenario: L120 BR-76 身故證據
    Given BR-76 身故證據
    When 核對第 3 階段寫入前提
    Then 同筆交易先寫 death_finding_evidence 後寫 death_findings，每次查證至少一份已收到的憑證，證據集隨即封存。更正或撤銷追加較晚查證

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L121"}
  @L121 @family
  Scenario: L121 BR-78 額度
    Given BR-78 額度
    When 核對第 4 階段寫入前提
    Then 家庭 FAMILY 及團體 GROUP 先登實際成員、異動與資格證據，再按各採計日綁定 run_memberships。保留款可先於立案建立，轉用前以 hold_assignments 指定審理單元

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L122"}
  @L122 @version
  Scenario: L122 BR-79 理算
    Given BR-79 理算
    When 核對第 5 階段寫入前提
    Then 先提交來源，再以 SERIALIZABLE 建立理算。物化本次可見性，綁定事實、給付基礎、成員及憑證後才可封存。若觸發 40001，整筆交易重新讀取與重試

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L123"}
  @L123 @award @death
  Scenario: L123 BR-75、76 核賠
    Given BR-75、76 核賠
    When 核對第 6 階段寫入前提
    Then 封存前驗證給付依據，決定前驗算給付金額，封印前登錄採信的死亡及原因。拒賠可不採信死亡事實，有填仍須核對

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L124"}
  @L124 @ratio
  Scenario: L124 BR-71 受益權
    Given BR-71 受益權
    When 核對第 7 階段寫入前提
    Then 正額分配必填核定條件。偏離契約時需明確指出 allocation_override_evidence，不得僅填原因。已付追收與同額更正另見下文

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L125"}
  @L125 @recipient
  Scenario: L125 BR-81 受領
    Given BR-81 受領
    When 核對第 8 階段寫入前提
    Then 逐分配核定收款人、本息和代領依據。先確定受領明細，再用受領明細鍵預占。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L126"}
  @L126 @request @finance
  Scenario: L126 BR-74 請款
    Given BR-74 請款
    When 核對第 9 階段寫入前提
    Then 兩版共用財務參考庫。請款核准、執行、實付及取消均由財務控制。理賠按對外事件序號核銷

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L163"}
  @L163 @request @recipient @interest @death
  Scenario: L163 四行請款
    Given 四行請款
    When 檢查兩庫送達、回報順序與冪等、代理憑證、改派及未付額、起息、停息及重新分段、死亡版本、證據時序及近因採信
    Then 同一收款人、兩個審理單元分別核定身故 60 萬與意外身故 120 萬。各自完成分配、應付期限規則、文件齊備認定、付款期限及證據。分別寫入遲延利息計算與計息區段、授權、核定及結算調整，使用相同授權鍵，按累計差額入帳 3,000、6,000。先核准結算，兩筆分配各自核定同一收款人的本息，再引用兩個受領明細鍵以同一請款預占 603,000 與 1,206,000，利息欄各填 3,000 與 6,000。查兩端各四行合計 1,809,000，禁止直接繞過利息決定

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L164"}
  @L164 @request @decision @pay
  Scenario: L164 改判後原單
    Given 改判後原單
    When 檢查兩庫送達、回報順序與冪等、覆核分權與逐項准駁、預占、超付及重送
    Then 先保存原單明細鍵、用途及金額。原 60 萬已付，同一人同一權利日重審改核 65 萬，引用原決定及原分配，按 REASSESSMENT 登錄累計權利 65 萬與相同期次義務，僅新增 5 萬給付及分配。新單 5 萬且原單逐鍵不變。另測同核賠未付重分與已付追收

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L165"}
  @L165 @version @impact
  Scenario: L165 併發
    Given 併發
    When 檢查當時可見性及完整重播、遲到資料與未曾採用的關聯
    Then 交易甲先寫事實更正但不提交，乙建立理算採用舊版並提交，再提交甲。乙後續封存、覆核仍採舊版，新理算可見更正，受影響清單能追到乙。另測取消與執行競爭、保留款重用

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L166"}
  @L166 @event @death @family @award @split
  Scenario: L166 拒絕路徑
    Given 拒絕路徑
    When 檢查事件時序與結案條件、死亡版本、證據時序及近因採信、家庭或團體成員有效期、上限或倍數的條款依據、新舊受益權、分期及守恆
    Then 空事件、錯誤標的、遲到死亡證據、全數排除、無契約上限依據、錯誤群組、無變動更正、無關決定過帳、補寫已入帳平衡分錄、取消後付款、直接清空歷程都應失敗

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L331"}
  @L331 @ratio @split
  Scenario: L331 100 萬按 3/5、2/5，寫成 50 萬、50 萬
    Given 100 萬按 3/5、2/5，寫成 50 萬、50 萬
    When 檢查順位、比例及尾差、新舊受益權、分期及守恆
    Then 總額雖相同，比例核對拒絕。60 萬、40 萬通過比例檢查

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L332"}
  @L332 @ratio @split
  Scenario: L332 三人均分 100 元，精度 0
    Given 三人均分 100 元，精度 0
    When 檢查順位、比例及尾差、新舊受益權、分期及守恆
    Then 依鍵序分 34、33、33。比例和超過或不足 1 均拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L333"}
  @L333 @ratio @group @term
  Scenario: L333 同保單身故給付及意外給付指定不同，或團險另一成員
    Given 同保單身故給付及意外給付指定不同，或團險另一成員
    When 檢查順位、比例及尾差、個別成員資格與權益、效期邊界及追溯批改
    Then 錯用指定版本拒絕。順位遞補須留原因及依據

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L334"}
  @L334 @recipient @request @interest
  Scenario: L334 同一受款人收身故本金 60 萬、意外本金 120 萬、兩筆利息 3,000 及 6,000
    Given 同一受款人收身故本金 60 萬、意外本金 120 萬、兩筆利息 3,000 及 6,000
    When 檢查代理憑證、改派及未付額、兩庫送達、回報順序與冪等、起息、停息及重新分段
    Then 財務單一受款查詢取得四行、兩個給付項目，合計 1,809,000。代領不得改受益人

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L335"}
  @L335 @request @refund
  Scenario: L335 改判後重送原請款、重複回報、先付後受理、撤單後實付、回報與憑證不同單
    Given 改判後重送原請款、重複回報、先付後受理、撤單後實付、回報與憑證不同單
    When 檢查兩庫送達、回報順序與冪等、退匯拆分與原行對應
    Then 原行鍵與用途維持不變。重送不得再付，其餘異常不得入帳

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L336"}
  @L336 @finance @request
  Scenario: L336 單獨建財務庫或理賠庫
    Given 單獨建財務庫或理賠庫
    When 檢查跨庫對帳及入帳凍結、兩庫送達、回報順序與冪等
    Then 各自 DDL 不依賴另一庫。財務使用者無理賠庫權限亦可查給付用途

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L461"}
  @L461 @diagnosis @assess @term
  Scenario: L461 A、B 共用診斷。B 等待期未滿，建議拒賠卻直接核准
    Given A、B 共用診斷。B 等待期未滿，建議拒賠卻直接核准
    When 檢查診斷與各條款認定分離、同日多次認定、差額及採用版、效期邊界及追溯批改
    Then review7 阻擋。合法例外須有事前授權。A 不變

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L462"}
  @L462 @interest @doc
  Scenario: L462 1/05 齊備，1/20 到期，2/10 才核定
    Given 1/05 齊備，1/20 到期，2/10 才核定
    When 檢查起息、停息及重新分段、各受益人文件及付款期限
    Then 1/05 可存 PAYMENT，1/21 即可依 v_current_deadlines 查詢逾期，不需要 allocation

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L463"}
  @L463 @surgery @impact
  Scenario: L463 手術原排除，補證後歸入審理單元
    Given 手術原排除，補證後歸入審理單元
    When 檢查同場同部位與限次、遲到資料與未曾採用的關聯
    Then 追加 candidate_results，重審結案核對最新一筆

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L464"}
  @L464 @decision @interest
  Scenario: L464 同日同人 A 從三萬降至兩萬，B 從兩萬升至三萬
    Given 同日同人 A 從三萬降至兩萬，B 從兩萬升至三萬
    When 檢查覆核分權與逐項准駁、起息、停息及重新分段
    Then 按兩個 obligation_id 分別沖減或追收一萬、補付一萬。只入淨額零會失敗

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L465"}
  @L465 @interest @pay
  Scenario: L465 本金十萬、已核息兩千，匯六萬含息兩千
    Given 本金十萬、已核息兩千，匯六萬含息兩千
    When 檢查起息、停息及重新分段、預占、超付及重送
    Then 實付本金五萬八千，後續本金上限四萬二千。純本金匯六萬時上限四萬

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L466"}
  @L466 @interest @decision
  Scenario: L466 本金結清，尚無利息判斷
    Given 本金結清，尚無利息判斷
    When 檢查起息、停息及重新分段、覆核分權與逐項准駁
    Then check_completion 阻擋。補零額結論或完成有息履行後再結案

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L467"}
  @L467 @interest @recover
  Scenario: L467 已付利息兩千，改判一千五百
    Given 已付利息兩千，改判一千五百
    When 檢查起息、停息及重新分段、追回與更正區別
    Then 利息應收五百，本金不變。實收五百後應收歸零

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L468"}
  @L468 @recover
  Scenario: L468 七月追三萬、八月追兩萬，已收兩萬全歸七月
    Given 七月追三萬、八月追兩萬，已收兩萬全歸七月
    When 檢查追回與更正區別
    Then 七月未收一萬、八月兩萬。撤銷八月只沖兩萬。若已收歸八月則不得再沖該來源，改判應補付兩萬

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L478"}
  @L478 @diagnosis @decision
  Scenario: L478 共同診斷 D1，附約 A的初期癌症
    Given 共同診斷 D1，附約 A的初期癌症
    When 採用A1 判為初期，A2 等待期通過
    Then 核准 100,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L479"}
  @L479 @diagnosis @decision
  Scenario: L479 共同診斷 D1，附約 A的重度癌症
    Given 共同診斷 D1，附約 A的重度癌症
    When 採用A3 未達重度定義
    Then 拒賠

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L480"}
  @L480 @diagnosis @term @decision
  Scenario: L480 共同診斷 D1，附約 B的首次癌症
    Given 共同診斷 D1，附約 B的首次癌症
    When 採用B1 符合首次，B2 等待期未滿
    Then 拒賠，保留 B1 符合的結論

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L481"}
  @L481 @diagnosis @term @decision
  Scenario: L481 共同診斷 D1，附約 C的一次金
    Given 共同診斷 D1，附約 C的一次金
    When 採用C1 符合舊版定義
    Then 核准 200,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L500"}
  @L500 @other @impact
  Scenario: L500 D1 首次他保給付
    Given D1 首次他保給付
    When 檢查他保是否實付及沖回、遲到資料與未曾採用的關聯
    Then 先登外部給付與憑證，按收據行登 other_payment_expenses。以 OTHER 和 payment_id 查 v_impacted_units23，涵蓋曾引用該費用的理算、申請行及其下游，未命中則查 v_unrouted23。部分命中仍須核對未配對行。由 other_payment_reviews 連回原決定。與 CHANGE 同時存在時 v_review_deltas22 仍每次複查一列。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L501"}
  @L501 @surgery @version
  Scenario: L501 D2 同一手術更正
    Given D2 同一手術更正
    When 檢查同場同部位與限次、當時可見性及完整重播
    Then 同一交易先寫 fact_changes、change_sources，再按 change_id 寫 procedure_encounters 及 procedure_sites，最後寫 h_procedures。延後外鍵檢查到提交，版本完成後禁止補行。每版寫完整部位集合。原 procedure_id 不變，從 run_fact_changes 回查當次版本。修正場次或撤除側別都須另建版本。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L502"}
  @L502 @refund @pay
  Scenario: L502 D3 部分退匯
    Given D3 部分退匯
    When 檢查退匯拆分與原行對應、預占、超付及重送
    Then 原付款保留。部分退匯只重開涉及的審理單元，未退回的其他分配不重開。整筆退匯可沿用 payout_reversals。逐次則同交易寫 payment_returns 與 payment_return_lines，每次使用不同銀行憑證。兩途徑互斥。v_payment_parts 的一筆付款分配現在可能有多行，歷史查詢按實付日與各次退回日切分，當前淨額只加總 reversed_on 為空者。RETURN 以 return_id 追查受影響項目及利息。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L503"}
  @L503 @other @exp
  Scenario: L503 D4 同費用扣抵
    Given D4 同費用扣抵
    When 檢查他保是否實付及沖回、原始支出、合法性及同池重複
    Then 先登 run_expenses 與 run_other_payments，再寫 run_payment_expenses。兩端以同一收據行連接，按分攤保存收據原幣、他保原幣及案件幣。封存核對各幣上限及合計。同幣必須相等，異幣匯率、精度與換算仍須核實採用的匯兌證據。非費用型給付且沒有費用列時不要求虛構收據。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L570"}
  @L570 @event
  Scenario: L570 案件 09:00 開立、11:00 重開
    Given 案件 09:00 開立、11:00 重開
    When 單元事件 10:59
    Then 拒絕。單元不得早於本輪案件起點。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L571"}
  @L571 @event
  Scenario: L571 最後單元事件 14:00
    Given 最後單元事件 14:00
    When 案件 13:59 結案
    Then 拒絕。案件結案須涵蓋全部已登錄單元事件。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L572"}
  @L572 @event @decision
  Scenario: L572 本金重審 15:00
    Given 本金重審 15:00
    When 沿用 15:00 決定結案
    Then 拒絕。跨串流同時點無先後證據，要求較晚的新決定。行政重開仍可沿用。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L573"}
  @L573 @event @pay
  Scenario: L573 付款序號 1 在 16:00
    Given 付款序號 1 在 16:00
    When 序號 2 在 15:59
    Then 拒絕。序號正確仍不能倒填。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L805"}
  @L805 @version
  Scenario: L805 歷程寫入步驟一
    Given 歷程寫入步驟一
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 先寫 fact_changes，entity_name 填原表名。ASSERT 初登無前版。其餘指定唯一前版，禁止分叉。登錄時間由資料庫覆寫，actor_ref 應由身分驗證服務提供。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L806"}
  @L806 @version
  Scenario: L806 歷程寫入步驟二
    Given 歷程寫入步驟二
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 同交易寫 change_sources。除初登外至少一份依據，不能晚於異動。內容寫入後禁止補掛。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L807"}
  @L807 @version
  Scenario: L807 歷程寫入步驟三
    Given 歷程寫入步驟三
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 再寫同鍵 h_ 明細。CORRECT 保持原主鍵，REISSUE 用於同一事實換發新鍵，例如已引用的量測改由新評估鍵重發。新一次實際評估應另行 ASSERT。舊列保留外鍵，業務讀取依 BR-79 的 v_projection_status 取 CURRENT。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L808"}
  @L808 @version
  Scenario: L808 歷程寫入步驟四
    Given 歷程寫入步驟四
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 關聯按完整欄位 REVOKE 或 RESTORE，不可覆寫。改掛先撤舊再建新。歷程永不刪除，撤銷僅移除現況投影。已凍結的審理範圍改開替代單元，已分攤收據另發新憑證及分攤，維持舊外鍵。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L809"}
  @L809 @version
  Scenario: L809 歷程寫入步驟五
    Given 歷程寫入步驟五
    When 依順序逐項審查並核對SERIALIZABLE 交易內的操作與拒絕條件
    Then 資料庫檢查前版、內容類別、現況規則及完整性。衝突整筆回滾，重新讀取後重試。一般服務禁止建觸發器、停用約束、TRUNCATE 及直接變更投影。觸發深度防誤寫，權限另由部署控管。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1115"}
  @L1115 @exp @award
  Scenario: L1115 純實支
    Given 純實支
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then 每個商品給付規則版本必填 benefit_rules.expense_limited。同幣純實支為真，定額或混合為假。未知須補查，禁止默認。純實支核定不得超過認列費用。跨版本更正須按原條款逐版核對，舊標記無法推知全部歷史。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1116"}
  @L1116 @doc
  Scenario: L1116 文件
    Given 文件
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then requirement_ref 是單元內的請求序號，兩位權利人的同一種文件各有序號。共同需求影響所有採用者，個人需求只影響本人。兩人可同時齊備，同人同時點及共同範圍重送均拒絕。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1117"}
  @L1117 @split
  Scenario: L1117 分配
    Given 分配
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then allocation_decision_id 識別分配，claim_decision_id 引用核賠的 decision_id。首次 INITIAL。核賠鍵改變用 REASSESSMENT。原核賠下未付移轉 TRANSFER、未付失權重分 DISQUALIFICATION 逐筆配對。已付追收用 RECOVERY，其他更正用 CORRECTION。服務核對原因與原件。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1118"}
  @L1118 @settle
  Scenario: L1118 結算
    Given 結算
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then 先配置批次 UUID，在同一交易寫入所有明細，明細對主檔的外鍵延至提交檢查。再用獨立的 INSERT 寫入核准主檔，此時逐行重讀餘額，確認無在途款、分配最新且已封存。空批次、缺主檔或核准後補行均拒絕。之後另發指令，付款再驗最新批次與餘額。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1119"}
  @L1119 @metric @item
  Scenario: L1119 外鍵
    Given 外鍵
    When 依控制點逐項審查並核對輸入及拒絕條件
    Then 移除 8 條已由非空複合鍵保障的直接引用，涉及審理單元、量表觀察、候選手術結果、逐期權利、付款指令行及追收釋放。候選手術一旦指派，須當下符合相同案件與給付項次。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1209"}
  @L1209 @ratio @split
  Scenario: L1209 失權後重分，第 25 條
    Given 失權後重分，第 25 條
    When 檢查順位、比例及尾差、新舊受益權、分期及守恆
    Then 原分甲、乙、丙各 500、300、200 萬，尚未付款。甲失權後乙、丙按 3 比 2 取得 600、400 萬。保留一次核賠及兩次分配。DISQUALIFICATION 沖減甲 500 萬，新增乙 300 萬、丙 200 萬，以移轉明細配對。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1210"}
  @L1210 @transfer @inst
  Scenario: L1210 未領款移轉，第 32 條
    Given 未領款移轉，第 32 條
    When 檢查未領權利移轉、分期存續與停付
    Then 失智保險金原權利 100 萬，已付本人 40 萬。TRANSFER 版保留本人 40 萬，另列身故受益人 60 萬。僅沖減並移轉同一義務未付的 60 萬。移轉 100 萬、跨義務或來源與去向不平應拒絕。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1211"}
  @L1211 @doc @interest
  Scenario: L1211 兩人補件不同日
    Given 兩人補件不同日
    When 檢查各受益人文件及付款期限、起息、停息及重新分段
    Then 共同文件加各自文件，分別建立齊備及付款期限。甲 1 月 5 日齊備，乙 1 月 12 日齊備。乙的補件不得使甲的期限消失。有個別文件要求時不可回退採用共同期限。各分配分別核息。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1212"}
  @L1212 @offset @settle
  Scenario: L1212 同一借款跨兩給付抵銷，第 26 條
    Given 同一借款跨兩給付抵銷，第 26 條
    When 檢查債權順位與未付沖減、結算快照與扣項授權
    Then 本金、利息、欠費各建債權行。欠款 8 萬，第一項抵 5 萬，第二項最多抵 3 萬。每筆 OFFSET 對一筆債權，按生效日切分計息本金。晚到抵銷由服務重提受影響的利息決定。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1213"}
  @L1213 @stay @limit
  Scenario: L1213 跨週年 6 晚
    Given 跨週年 6 晚
    When 檢查住院合併條件與日數、累計、跨年及併發限額
    Then 主理算保留基準日，另按 4 晚及 2 晚建兩個步驟和期間，分別取承保條件。日額 1,000 與 1,500 時合計 7,000。期間越界拒絕，服務核對條文、適用優先序及是否重疊或漏算。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1214"}
  @L1214 @term @award
  Scenario: L1214 增額另起等待期
    Given 增額另起等待期
    When 檢查效期邊界及追溯批改、上限或倍數的條款依據
    Then 此為假設測試。若原件明訂，依不同承保條件和日期分步判斷。未取得依據時不得自動新增等待期。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1215"}
  @L1215 @term @version
  Scenario: L1215 年齡追溯更正，第 31 條
    Given 年齡追溯更正，第 31 條
    When 檢查效期邊界及追溯批改、當時可見性及完整重播
    Then 同一更正原件可跨險種引用。各理算以 run_corrections 留存所涉條件與處理方式。事故後始發現因保險公司錯誤而溢繳保費時，依保費比例調額的示例為 100 萬乘 12,000 除 10,000 得 120 萬。僅退費的條款不得套用同一調額公式。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1216"}
  @L1216 @other @version
  Scenario: L1216 他保通報撤銷
    Given 他保通報撤銷
    When 檢查他保是否實付及沖回、當時可見性及完整重播
    Then 契約查證版本變更仍沿用 external_payment_events。原報 5 萬後更正為零，舊理算維持原值，新理算可明列採用零。拒絕採用當時已被更正的版本、同幣超認及異幣正額無換算憑據。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1247"}
  @L1247 @term
  Scenario: L1247 期間與效力
    Given 期間與效力
    When 依階段逐項審查並核對寫入與驗證
    Then policy_periods 固定週年基準，coverage_periods 記首次、續保及展期。premium_payment_terms 和 contract_value_records 各自追加。理算採用 run_periods、run_contract_values。服務按週年、繳費期及條款指定日期選當時已知版本，處理寬限、等待、復效及閏日。保額批改不重設保單年度

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1248"}
  @L1248 @plan
  Scenario: L1248 計畫與單位
    Given 計畫與單位
    When 依階段逐項審查並核對寫入與驗證
    Then 先建立計畫版本及各範圍標準條件，再以 coverage_plan_selections 連結承保條件和投保單位。scope_code 用計畫內的給付代碼或全計畫代碼。標準值、個別特約及團險單位資格分開。服務依適用條款決定覆蓋順序，相同條件不重複累加。首次選用後不准補寫該版標準條件

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1249"}
  @L1249 @incident @surgery
  Scenario: L1249 時間與場次
    Given 時間與場次
    When 依階段逐項審查並核對寫入與驗證
    Then 只有日期時沿用事故修訂日，知道確切時刻或區間才寫 incident_windows。run_coverage_clocks 存精確判斷時點及契約時區，換算後須等於保障基準日。同日有日內異動且時刻不明時停止自動核定，不猜測午夜。時區使用所在地的 IANA 名稱，日光節約重複時段或跨界區間交人工查證。條款適用及金額仍按契約日取值

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1250"}
  @L1250 @term
  Scenario: L1250 個別效力
    Given 個別效力
    When 依階段逐項審查並核對寫入與驗證
    Then coverage_status 先依已知截止時間篩選，再按當地日期、日內時間及登錄順序取值。整日事件先於當日日內事件。整體停效或終止時禁止核給，整體有效時再套用個別對象異動。未有個別異動者沿用整體狀態。團險仍須另外查加保及成員資格。不可將主約終止直接推定為全體附約終止

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1251"}
  @L1251 @period @assess
  Scenario: L1251 事件及持續資格
    Given 事件及持續資格
    When 依階段逐項審查並核對寫入與驗證
    Then 同一事件可分屬多種判準。先列事故版本，再掛就醫及處置，採用後凍結名單。服務核對同人、同院、病因、場次、部位、側別與時間窗邊界。每段資格連向認定，記中斷與重新起算，重評另建版本。服務逐日檢查資格連續性及屆滿日生存證明

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1252"}
  @L1252 @elect
  Scenario: L1252 選擇與互斥
    Given 選擇與互斥
    When 依階段逐項審查並核對寫入與驗證
    Then 先登錄共同範圍與所有候選單元，再追加選擇、撤回或條款互斥裁定。相同選項可以包含多個給付項目。撤回時選項留空。核給須採有效選擇，其他選項若已有未被改判的核給則擋下。改選先處理原決定及款項。服務驗證代理權、可否改選與候選清單完整性。純互斥且沒有已核給來源時也要建立範圍

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1253"}
  @L1253 @other
  Scenario: L1253 其他保險
    Given 其他保險
    When 依階段逐項審查並核對寫入與驗證
    Then 同一保單依 BR-30 核對前項權利。跨保單、跨公司依 other_insurance_coverages 查證契約及要保時間，同公司可另連承保鍵。已付通報按同一來源逐版追加，撤銷記零。保留憑據及費用分攤。服務確認收據正副本、法定例外、同人同費用、匯率與防重。不得同時扣抵同一筆內部決定與外部通報

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1254"}
  @L1254 @calc @share
  Scenario: L1254 理算依據 與 運算
    Given 理算依據 與 運算
    When 依階段逐項審查並核對寫入與驗證
    Then 採用表按需要連回原版本。coordination_shares 保存順位、分攤及超額退費。calculation_steps 的運算代碼和進位方式由本次規則包解讀，運算元依序指向較早步驟或原始輸入。只把實際入總額的輸出連到理算行，避免中間結果再次計入。服務重算公式、驗證運算元完整及檢查例外

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1255"}
  @L1255 @limit @hold
  Scenario: L1255 限額與保額
    Given 限額與保額
    When 依階段逐項審查並核對寫入與驗證
    Then 尚未申請但已知的應付事由可先預占或保留。每筆保留採最後狀態，釋放或轉正式後不得重啟。轉正式時在同一交易登錄正額異動並將保留歸零。v_limit_availability 可用量為 ceiling 減 used_qty 及 held_qty。服務核對轉正式的金額、事由及帳戶，按規則回溯遲到資料。準備金獨立估列

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1256"}
  @L1256 @restore
  Scenario: L1256 保額異動
    Given 保額異動
    When 依階段逐項審查並核對寫入與驗證
    Then v_coverage_balances 顯示各原約定金額加全部過帳的餘額。歷史查詢須另按生效時間和登錄截止時間篩選異動。理賠耗用連已採用的條件，恢復或調整須附證。更換條件時由服務核對期初餘額及移轉，禁止重複耗用。decision_effects 可在封存前連到因核定而發生的承保效力異動。須待實際給付才終止者，由 實付異動 連到付款行及同一保單的效力事件。退匯後由服務依約追認效力，追加更正事件

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1342"}
  @L1342 @assess
  Scenario: L1342 PROGRESSION，病況加重，例如失能等級變動
    Given PROGRESSION，病況加重，例如失能等級變動
    When 選擇本次應採信的認定版本
    Then 新適用日前可採原認定，同日變動靠作成時點區別

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1343"}
  @L1343 @assess
  Scenario: L1343 REASSESSMENT，定期重評、改善、復發
    Given REASSESSMENT，定期重評、改善、復發
    When 選擇本次應採信的認定版本
    Then 自新適用日起重評，另一次獨立事故使用新事由

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1344"}
  @L1344 @assess @version
  Scenario: L1344 CORRECTION，補件證實原判斷有誤
    Given CORRECTION，補件證實原判斷有誤
    When 選擇本次應採信的認定版本
    Then 更正已知後原判斷退出本次採信，可追溯適用

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1345"}
  @L1345 @assess
  Scenario: L1345 REVOCATION，原結論撤銷
    Given REVOCATION，原結論撤銷
    When 選擇本次應採信的認定版本
    Then 後次使用判準預先登錄的 REVOKED，必須另有有效結果才能核賠，包括不符合的判斷

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1346"}
  @L1346 @assess
  Scenario: L1346 CONFIRMATION，維持原結果
    Given CONFIRMATION，維持原結果
    When 選擇本次應採信的認定版本
    Then 須同一結果，可保留原判斷

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1347"}
  @L1347 @assess
  Scenario: L1347 COMPARISON，比較其他意見
    Given COMPARISON，比較其他意見
    When 選擇本次應採信的認定版本
    Then 保留兩者，服務決定採信理由

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1353"}
  @L1353 @assess @decision
  Scenario: L1353 同一項由 10 萬改為 100 萬
    Given 同一項由 10 萬改為 100 萬
    When 新決定記 100 萬，prior_decision_id 指向原決定，v_decision_delta 算出增額 90 萬
    Then 累計核定本金 100 萬

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1354"}
  @L1354 @prior @decision
  Scenario: L1354 不同項，條款要求差額給付
    Given 不同項，條款要求差額給付
    When 重度項列 100 萬與 −10 萬，引用輕度項的封存決定，重度項核定 90 萬
    Then 累計核定本金 100 萬

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1355"}
  @L1355 @item @decision
  Scenario: L1355 不同項，條款獨立給付
    Given 不同項，條款獨立給付
    When 不設定協調規則，重度項另核 100 萬
    Then 累計核定本金 110 萬

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1356"}
  @L1356 @prior @elect
  Scenario: L1356 不同項，先給付即互斥或終止
    Given 不同項，先給付即互斥或終止
    When 保留前項決定，後項拒賠並說明理由
    Then 累計核定本金 10 萬

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1379"}
  @L1379 @doc @interest
  Scenario: L1379 A 初期癌症，文件齊備日1/05，年率10%，本金100,000
    Given A 初期癌症，文件齊備日1/05，年率10%，本金100,000
    When 依案例的計息規則計算
    Then 期限1/20，起息日1/21

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1380"}
  @L1380 @doc @interest
  Scenario: L1380 C 一次金，文件齊備日1/10，年率5%，本金200,000
    Given C 一次金，文件齊備日1/10，年率5%，本金200,000
    When 依案例的計息規則計算
    Then 期限1/25，起息日1/26

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1386"}
  @L1386 @interest
  Scenario: L1386 A 1/21 至 1/31，10，100,000
    Given A 1/21 至 1/31，10，100,000
    When 依原例年率及日數分段計息
    Then 本段利息 273.9726

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1387"}
  @L1387 @interest @pay
  Scenario: L1387 A 1/31 至 2/02，2，60,000
    Given A 1/31 至 2/02，2，60,000
    When 依原例年率及日數分段計息
    Then 本段利息 32.8767

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1388"}
  @L1388 @interest
  Scenario: L1388 A 2/02 至 2/04，2，停計
    Given A 2/02 至 2/04，2，停計
    When 依原例年率及日數分段計息
    Then 本段利息 0

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1389"}
  @L1389 @interest
  Scenario: L1389 A 2/04 至 2/07，3，60,000
    Given A 2/04 至 2/07，3，60,000
    When 依原例年率及日數分段計息
    Then 本段利息 49.3151

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1390"}
  @L1390 @interest
  Scenario: L1390 C 1/26 至 1/30，4，200,000
    Given C 1/26 至 1/30，4，200,000
    When 依原例年率及日數分段計息
    Then 本段利息 109.5890

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1473"}
  @L1473 @item @surgery
  Scenario: L1473 手術附約 03，第一次手術，S01
    Given 手術附約 03，第一次手術，S01
    When 依契約項次及發生鍵查詢
    Then 核准，按已核金額給付

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1474"}
  @L1474 @item @surgery @doc
  Scenario: L1474 手術附約 03，第二次手術，S02
    Given 手術附約 03，第二次手術，S02
    When 依契約項次及發生鍵查詢
    Then 待補件，核對病歷

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1475"}
  @L1475 @item @surgery @decision
  Scenario: L1475 手術附約 03，第三次手術，S03
    Given 手術附約 03，第三次手術，S03
    When 依契約項次及發生鍵查詢
    Then 部分核准，通知核減理由

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1476"}
  @L1476 @incident @item
  Scenario: L1476 傷害附約 01，整次事故，A01
    Given 傷害附約 01，整次事故，A01
    When 依契約項次及發生鍵查詢
    Then 尚未建立審理單元，建立本次事故的審理單元

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1497"}
  @L1497 @limit @decision
  Scenario: L1497 前年度原占用100,000
    Given 前年度原占用100,000
    When 將用量更正為0
    Then 過帳 −100,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1498"}
  @L1498 @limit @decision
  Scenario: L1498 新年度原占用0
    Given 新年度原占用0
    When 將用量更正為100,000
    Then 過帳 +100,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1510"}
  @L1510 @stay @decision
  Scenario: L1510 B 醫療附約，01，住院日額
    Given B 醫療附約，01，住院日額
    When 依契約項次及發生鍵查詢
    Then 已核定，核准，20,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1511"}
  @L1511 @stay @decision
  Scenario: L1511 B 醫療附約，02，加護病房
    Given B 醫療附約，02，加護病房
    When 依契約項次及發生鍵查詢
    Then 已核定，拒賠，0

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1512"}
  @L1512 @surgery @decision
  Scenario: L1512 B 醫療附約，03，手術
    Given B 醫療附約，03，手術
    When 依契約項次及發生鍵查詢
    Then 已核定，部分核准，30,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1513"}
  @L1513 @doc @item
  Scenario: L1513 B 醫療附約，04，出院療養
    Given B 醫療附約，04，出院療養
    When 依契約項次及發生鍵查詢
    Then 待補件，尚無，—

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1514"}
  @L1514 @review @surgery
  Scenario: L1514 C 傷害附約，01，手術
    Given C 傷害附約，01，手術
    When 依契約項次及發生鍵查詢
    Then 申覆重審，原核准，10,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1515"}
  @L1515 @diagnosis @item
  Scenario: L1515 D 附加條款，01，特定疾病額外給付
    Given D 附加條款，01，特定疾病額外給付
    When 依契約項次及發生鍵查詢
    Then 審查中，尚無，—

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1615"}
  @L1615 @stay @calc
  Scenario: L1615 住院，10 日乘以日額 2,000
    Given 住院，10 日乘以日額 2,000
    When 計算該行增減額
    Then 20,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1616"}
  @L1616 @stay @calc
  Scenario: L1616 加護加成，3 日乘以加成 2,000
    Given 加護加成，3 日乘以加成 2,000
    When 計算該行增減額
    Then 6,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1617"}
  @L1617 @surgery @calc
  Scenario: L1617 手術，按當時手術表
    Given 手術，按當時手術表
    When 計算該行增減額
    Then 30,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1618"}
  @L1618 @ded @calc
  Scenario: L1618 自負額，同次事故扣一次
    Given 自負額，同次事故扣一次
    When 計算該行增減額
    Then −3,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1619"}
  @L1619 @limit @calc
  Scenario: L1619 超限扣減，按已用額及剩餘上限
    Given 超限扣減，按已用額及剩餘上限
    When 計算該行增減額
    Then −5,000

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1627"}
  @L1627 @event
  Scenario: L1627 案件
    Given 案件
    When 測試路徑 受理 → 審查中 → 部分完成 → 結案 → 重啟
    Then 必須阻止 仍有未結審理單元直接結案

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1628"}
  @L1628 @event @decision
  Scenario: L1628 審理單元
    Given 審理單元
    When 測試路徑 待查 → 補件 → 理算 → 核定 → 部分支付 → 結清，或拒賠後申覆重啟
    Then 必須阻止 已拒賠的核定產生給付，豁免義務產生現金期款

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1629"}
  @L1629 @pay
  Scenario: L1629 支付
    Given 支付
    When 測試路徑 建立 → 送出 → 成功，或失敗後重新送出
    Then 必須阻止 重複入帳、失敗後繼續占用、成功後直接刪款

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1653"}
  @L1653 @death
  Scenario: L1653 一般身故、宣告死亡，事件記死亡日，查證另記所採基準日與查核時間，連到死亡證明、通報或法院文件
    Given 一般身故、宣告死亡，事件記死亡日，查證另記所採基準日與查核時間，連到死亡證明、通報或法院文件
    When 核對該給付項目的履行方式
    Then 逐人認定受益權，核定一期或多期本金

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1654"}
  @L1654 @incident @death
  Scenario: L1654 意外身故，受傷和死亡分開登錄並連結前後事件。每一原因可有不同給付要件認定
    Given 意外身故，受傷和死亡分開登錄並連結前後事件。每一原因可有不同給付要件認定
    When 核對該給付項目的履行方式
    Then 一般與意外給付分審理單元。傷害、身故均無須住院列

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1655"}
  @L1655 @dis @assess
  Scenario: L1655 失能、失能加重、長照，逐項登錄失能等級、工作能力或照護資格的查證結果。複查新增結果
    Given 失能、失能加重、長照，逐項登錄失能等級、工作能力或照護資格的查證結果。複查新增結果
    When 核對該給付項目的履行方式
    Then 核定引用本次及既往依據，續付按期核對資格

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1656"}
  @L1656 @due @inst
  Scenario: L1656 滿期、生存金、年金，直接從保單案件建立審理單元與契約到期基準，按條款查核生存
    Given 滿期、生存金、年金，直接從保單案件建立審理單元與契約到期基準，按條款查核生存
    When 核對該給付項目的履行方式
    Then 一次金只建一期。年金按已排定期次記錄，保證期後按需要複查

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1657"}
  @L1657 @waiver
  Scenario: L1657 保費豁免，核定連到適用的疾病或失能查證
    Given 保費豁免，核定連到適用的疾病或失能查證
    When 核對該給付項目的履行方式
    Then 逐項記免繳期間，不建立零元支付

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1658"}
  @L1658 @diagnosis @stay @surgery @exp
  Scenario: L1658 重大疾病、住院、手術、實支實付，按需要記確診、住院、病房、處置、量表與收據費用行
    Given 重大疾病、住院、手術、實支實付，按需要記確診、住院、病房、處置、量表與收據費用行
    When 核對該給付項目的履行方式
    Then 僅選取本項申請涵蓋的就醫事實，避免同張收據全額重複給付

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1659"}
  @L1659 @fund
  Scenario: L1659 投資型壽險，逐筆記錄已成交的基金贖回及評價日
    Given 投資型壽險，逐筆記錄已成交的基金贖回及評價日
    When 核對該給付項目的履行方式
    Then 依契約另行核定給付，不能直接把贖回淨額當作保險金

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12655"}
  @L12655 @plan @ded @limit
  Scenario: L12655 全鑫附表一，計畫一改二
    Given 全鑫附表一，計畫一改二
    When 套用所引條款核算並回查依據
    Then 住院醫療限額仍為 30 萬，自負額由 10 萬改為 20 萬，年度總額由 75 萬改為 50 萬。變更前理算仍連原計畫。核對計畫版本、單位和年度帳戶

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12656"}
  @L12656 @term @group
  Scenario: L12656 全鑫第十六條，同一附約下子女達終止條件，配偶仍有效
    Given 全鑫第十六條，同一附約下子女達終止條件，配偶仍有效
    When 套用所引條款核算並回查依據
    Then 只變更該子女的效力。子女保險年齡達 23 歲時配偶仍可有效。另測主約終止後依條款延續的附約，不可整批關閉

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12657"}
  @L12657 @term
  Scenario: L12657 全鑫第十六條，當地中午收到終止通知
    Given 全鑫第十六條，當地中午收到終止通知
    When 套用所引條款核算並回查依據
    Then 假設當時立即終止。上午九時效力有效，下午三時失效，只有當日日期時待查

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12658"}
  @L12658 @term @award @calc
  Scenario: L12658 憶心相守第十四、十五條，中重度免責期屆滿在第二年度，保額 100 萬
    Given 憶心相守第十四、十五條，中重度免責期屆滿在第二年度，保額 100 萬
    When 套用所引條款核算並回查依據
    Then 繳費期間內 100 萬，繳費期滿後 105 萬。首年度按年繳保險費總和的 1.02 倍計算。增額日不改週年

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12659"}
  @L12659 @stay @period
  Scenario: L12659 全鑫第十一條，同病同院，住院 1/1 至 1/5、1/15 至 1/20、2/10 至 2/15
    Given 全鑫第十一條，同病同院，住院 1/1 至 1/5、1/15 至 1/20、2/10 至 2/15
    When 套用所引條款核算並回查依據
    Then 14 日條件下前兩段合併。另按 綜合住院第二十條 的 90 日條件測試三段合併。該附約 第二條 另有 14 日事故定義，兩種目的分開送審，不預設優先順序

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12660"}
  @L12660 @elect @stay
  Scenario: L12660 綜合住院第十三條，選日額後同事故送審實支項目
    Given 綜合住院第十三條，選日額後同事故送審實支項目
    When 套用所引條款核算並回查依據
    Then 同一範圍只容許所選選項核給。兩案並行時重試後重讀，不能同時成立。超過 30 日部分另按條文加倍，入出院日都算，32 天對應 34 個日額

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12661"}
  @L12661 @surgery @limit
  Scenario: L12661 全鑫第九條，同次左膝手術及處置，另有右膝處置
    Given 全鑫第九條，同次左膝手術及處置，另有右膝處置
    When 套用所引條款核算並回查依據
    Then 左膝兩項互斥。右膝另查適用條件，不因同日一併排除。門診手術每保單年度最多六次，另占帳戶

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12662"}
  @L12662 @exp @other @ded
  Scenario: L12662 全鑫第八條，假設符合健保及其他給付要件，支出 28 萬、自負額 10 萬、他保 15 萬、限額 30 萬
    Given 全鑫第八條，假設符合健保及其他給付要件，支出 28 萬、自負額 10 萬、他保 15 萬、限額 30 萬
    When 套用所引條款核算並回查依據
    Then 先依第十二條確認除外及例外。若除外成立則 0，資格未明待查。僅在可給付且他保屬扣抵範圍時，公式 min(28−max(10,15),30−10) 得 13 萬。撤銷版及未附證明的通報不得作正額來源

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12663"}
  @L12663 @hold @limit
  Scenario: L12663 全鑫第十二條，年限 75 萬，已付 50 萬、已核未付 10 萬、已知應付未申請 8 萬
    Given 全鑫第十二條，年限 75 萬，已付 50 萬、已核未付 10 萬、已知應付未申請 8 萬
    When 套用所引條款核算並回查依據
    Then 同帳戶正式占用 60 萬、保留 8 萬，可用 7 萬。轉正後正式占用 68 萬、保留零，不重扣

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12664"}
  @L12664 @dis @due @assess
  Scenario: L12664 憶心相守第二條，輕度已核，後續中重度須持續 90 日
    Given 憶心相守第二條，輕度已核，後續中重度須持續 90 日
    When 套用所引條款核算並回查依據
    Then 分別作成要件認定，記中斷與重算，屆滿另核生存。依第十五條給付後才處理契約終止，不自動扣除輕度給付

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12665"}
  @L12665 @share @limit
  Scenario: L12665 憶心相守第十六條，示例上限 70 萬，先順位 30 萬，後兩筆 60 萬、40 萬同順位
    Given 憶心相守第十六條，示例上限 70 萬，先順位 30 萬，後兩筆 60 萬、40 萬同順位
    When 套用所引條款核算並回查依據
    Then 依要保時間排序，餘額 40 萬分攤 24 萬與 16 萬。無法區分先後須保留證據，超額退費另記。示例金額不代表法定上限

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12671"}
  @L12671 @policy @term
  Scenario: L12671 同一保單下主約 300 萬、癌症附約 100 萬、住院附約日額 2,000
    Given 同一保單下主約 300 萬、癌症附約 100 萬、住院附約日額 2,000
    When 檢查不同保障及項次的適用性、效期邊界及追溯批改
    Then 一張保單、三筆承保項目。批改其中一項時其餘項目的鍵與理算歷程不動

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12672"}
  @L12672 @policy @term
  Scenario: L12672 同一附約兩條款各約定 100 萬與 30 萬，後者 7 月 1 日到期
    Given 同一附約兩條款各約定 100 萬與 30 萬，後者 7 月 1 日到期
    When 檢查不同保障及項次的適用性、效期邊界及追溯批改
    Then 按不同條款鍵分開取值。7 月 1 日起後者不得核給，前者仍有效

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12673"}
  @L12673 @term @diagnosis
  Scenario: L12673 12 月 20 日確診，翌年 1 月 1 日保額調高至 150 萬，2 月才更正同次確診為重度
    Given 12 月 20 日確診，翌年 1 月 1 日保額調高至 150 萬，2 月才更正同次確診為重度
    When 檢查效期邊界及追溯批改、診斷與各條款認定分離
    Then 依確診日計算時仍取 100 萬。若原核 10 萬且條款全額給付，同項改判增額 90 萬。若為另次加重且契約准用增額後保額，改查加重日並另核等待期

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12674"}
  @L12674 @term @version
  Scenario: L12674 1 月生效的批改於 3 月才登錄
    Given 1 月生效的批改於 3 月才登錄
    When 檢查效期邊界及追溯批改、當時可見性及完整重播
    Then 2 月已知資料的核定維持原引用，3 月重算使用補登條件。漏引或錯引其他保單的條件時拒絕核定

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12675"}
  @L12675 @group @term
  Scenario: L12675 同一成員與另一成員分別約定日額 2,000 及 3,000
    Given 同一成員與另一成員分別約定日額 2,000 及 3,000
    When 檢查個別成員資格與權益、效期邊界及追溯批改
    Then 各理算只取得對應成員與共用條件，禁止引用其他成員的個別條件

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12676"}
  @L12676 @policy
  Scenario: L12676 同一保單號碼重複建檔、相同商品重複投保
    Given 同一保單號碼重複建檔、相同商品重複投保
    When 檢查不同保障及項次的適用性
    Then 第一種由唯一鍵拒絕，第二種以不同承保項次識別。跨保單依附及直接使用同保單扣抵表均拒絕，另走他保查證

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12677"}
  @L12677 @policy @term
  Scenario: L12677 條文改版但保額不變，或附約停效後復效
    Given 條文改版但保額不變，或附約停效後復效
    When 檢查不同保障及項次的適用性、效期邊界及追溯批改
    Then 改版沿用原金額，追加條款適用紀錄和對應規則，核給禁止混用舊規則。停效期間不得核給，復效後分別核對條文、條件及效力

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12683"}
  @L12683 @assess @diagnosis
  Scenario: L12683 1 月 5 日確診，1 月 8 日判輕度，2 月 1 日更正為自 1 月 5 日起重度
    Given 1 月 5 日確診，1 月 8 日判輕度，2 月 1 日更正為自 1 月 5 日起重度
    When 檢查同日多次認定、差額及採用版、診斷與各條款認定分離
    Then 1 月底的理算仍追到輕度。2 月知悉後重算同一基準日只准採重度為本次，確診紀錄仍一份

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12684"}
  @L12684 @assess @diagnosis
  Scenario: L12684 同樣日期，改為 2 月 1 日才加重
    Given 同樣日期，改為 2 月 1 日才加重
    When 檢查同日多次認定、差額及採用版、診斷與各條款認定分離
    Then 2 月知悉後重看 1 月仍可採輕度。2 月起採重度，輕度可作前次依據

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12685"}
  @L12685 @assess @diagnosis
  Scenario: L12685 同日同時兩份不同意見，另有一附約不符
    Given 同日同時兩份不同意見，另有一附約不符
    When 檢查同日多次認定、差額及採用版、診斷與各條款認定分離
    Then 同標的可存兩筆，同一理算禁止兩筆 CURRENT。另一附約獨立拒賠

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12686"}
  @L12686 @assess @dis
  Scenario: L12686 同一失能判準左右肢分評，左肢加重，右肢不變
    Given 同一失能判準左右肢分評，左肢加重，右肢不變
    When 檢查同日多次認定、差額及採用版、失能程度、持續期間及復工
    Then 兩個標的各一筆本次，左肢可帶前次，漏掉右肢或混入其他單元均拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12687"}
  @L12687 @dis @inst
  Scenario: L12687 長照重評改善後再次符合
    Given 長照重評改善後再次符合
    When 檢查失能程度、持續期間及復工、分期存續與停付
    Then 三次重評各有適用日，期款須回查該期資格，不能以最後狀態覆寫前期

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12688"}
  @L12688 @prior @assess
  Scenario: L12688 輕度項已核 10 萬，重度項扣前 100 萬
    Given 輕度項已核 10 萬，重度項扣前 100 萬
    When 檢查跨項扣減、先賠互斥、同日多次認定、差額及採用版
    Then 差額模式漏引來源、重複扣抵、引用未封存決定或負額行不符均拒絕。重度項再改為扣前 120 萬時新權利 110 萬，較原 90 萬增額 20 萬

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12712"}
  @L12712 @policy @item
  Scenario: L12712 不同保單誤配
    Given 不同保單誤配
    When 檢查不同保障及項次的適用性、漏審及錯派
    Then 審理單元觸發器拒絕。即使保單相同，未承保的人與保障組合亦由複合外鍵拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12713"}
  @L12713 @id
  Scenario: L12713 同號兩人
    Given 同號兩人
    When 檢查重號及人工歸戶
    Then 可各自持有相同制度與證號。服務禁止自動合併，並確認 persons 只對應 PERSON 主體

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12714"}
  @L12714 @death
  Scenario: L12714 公會通報後補死亡證明
    Given 公會通報後補死亡證明
    When 檢查死亡版本、證據時序及近因採信
    Then 第一次查證僅通報，第二次另建查證並引用兩份來源。服務核對人、事件、基準日和證明效力後才可核給

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12715"}
  @L12715 @item @incident
  Scenario: L12715 一次申請住院、手術及失能
    Given 一次申請住院、手術及失能
    When 檢查漏審及錯派、採用哪一版事故及多因
    Then 一筆送件、三個項目，可共用同一事故。按保障分案，服務核對所有事件、原因與查證均適用本案，禁止因多對多連接重複計算

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12716"}
  @L12716 @exp @med @stay
  Scenario: L12716 收據含住院 A 兩行、住院 B 一行及門診一行
    Given 收據含住院 A 兩行、住院 B 一行及門診一行
    When 檢查原始支出、合法性及同池重複、就醫實際配對與混合分類、住院合併條件與日數
    Then 檢視表為 MIXED、兩次住院。只申請 B 時只連 B 的費用行。服務拒絕跨事件、病房區間重疊及尚未配對的住院費用核付

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12717"}
  @L12717 @metric
  Scenario: L12717 巴氏量表原件載明 85 分
    Given 巴氏量表原件載明 85 分
    When 檢查量表門檻與單位
    Then 量表、版次、總分指標在目錄登錄，結果記 85。未施測不建結果，僅可由分項推算的總分不另存

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12718"}
  @L12718 @dis @waiver @prior
  Scenario: L12718 失能加重及純豁免
    Given 失能加重及純豁免
    When 檢查失能程度、持續期間及復工、豁免期間與非現金履行、跨項扣減、先賠互斥
    Then 若本次權利 50 萬且既付 30 萬，依條款只核差額 20 萬。純豁免只建免繳明細。服務阻止拒賠或純豁免產生現金期款

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12719"}
  @L12719 @due @inst
  Scenario: L12719 滿期或年金
    Given 滿期或年金
    When 檢查無事故到期及生存認定、分期存續與停付
    Then 免建事故與送件。依保障對象及條款指定受查人查核，需生存或持續失能證明時，缺證不得撥款

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12720"}
  @L12720 @split @ratio
  Scenario: L12720 兩名受益人
    Given 兩名受益人
    When 檢查新舊受益權、分期及守恆、順位、比例及尾差
    Then 核給 100 萬可分 60 萬及 40 萬。服務確認同版有權者各期本金合計等於核定額，代理人僅列實際收款人

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12721"}
  @L12721 @pay
  Scenario: L12721 分次支付
    Given 分次支付
    When 檢查預占、超付及重送
    Then 先按分配鍵分別彙總加減款和沖銷額，再以本金加有號加減款減有效沖銷額得未付額。不得超付，跨幣支付另核對換匯憑據。準備金經 claim_reserve_lines 按審理單元、分類與截止日加總異動

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12733"}
  @L12733 @item @policy
  Scenario: L12733 同案受理一次，按第 1 節列出六項，只立五筆
    Given 同案受理一次，按第 1 節列出六項，只立五筆
    When 檢查漏審及錯派、不同保障及項次的適用性
    Then 剩一筆出現在 v_unreviewed_benefits，整案不得結清。補立後六項可分別給付、拒賠、部分核准、補件及申覆

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12734"}
  @L12734 @item @surgery
  Scenario: L12734 同種類手術分屬兩個附約，另有加倍條款
    Given 同種類手術分屬兩個附約，另有加倍條款
    When 檢查漏審及錯派、同場同部位與限次
    Then 兩個項次獨立，修改條款不重複開款。跨保單依附、跨標的或未投保項次均拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12735"}
  @L12735 @term @incident
  Scenario: L12735 事故時停效、申請時已復效
    Given 事故時停效、申請時已復效
    When 檢查效期邊界及追溯批改、採用哪一版事故及多因
    Then 基準日仍在停效期不得核給。服務再檢查等待期、追溯更正及條款優先順序

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12736"}
  @L12736 @item @stay
  Scenario: L12736 申請時只知道住院或查無投保
    Given 申請時只知道住院或查無投保
    When 檢查漏審及錯派、住院合併條件與日數
    Then 允許分類空白。未承保以有理由的負向比對完成，待查或命中未分案禁止結清

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12737"}
  @L12737 @id @group
  Scenario: L12737 同號兩人或團員已離職
    Given 同號兩人或團員已離職
    When 檢查重號及人工歸戶、個別成員資格與權益
    Then 身分查證以原申報及覆核時間追溯，服務比對本人。無資格有負向證據可拒賠，缺依據不得核定

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12738"}
  @L12738 @incident @version
  Scenario: L12738 一事故兩原因、三份證據，重審取得第四份
    Given 一事故兩原因、三份證據，重審取得第四份
    When 檢查採用哪一版事故及多因、當時可見性及完整重播
    Then 使用新認定與新核定。原理算、已用事故版本及封存裁定不得補掛

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12739"}
  @L12739 @exp @med
  Scenario: L12739 一行 3,000 分屬兩住院 1,200 與 1,800
    Given 一行 3,000 分屬兩住院 1,200 與 1,800
    When 檢查原始支出、合法性及同池重複、就醫實際配對與混合分類
    Then 跨次分攤不得超額。同一實支池兩項合用第一段 800 加 500 拒絕。定額給付另算

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12740"}
  @L12740 @rule @decision
  Scenario: L12740 日額審理單元套手術規則，或理算 6 萬直接核 10 萬
    Given 日額審理單元套手術規則，或理算 6 萬直接核 10 萬
    When 檢查規則語意與輸出、覆核分權與逐項准駁
    Then 前者拒絕未授權規則，後者需具依據調整及重新覆核。服務驗證授權額及規則摘要

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12741"}
  @L12741 @limit
  Scenario: L12741 共用上限 30 萬，兩案同時各核 20 萬
    Given 共用上限 30 萬，兩案同時各核 20 萬
    When 檢查累計、跨年及併發限額
    Then NET 登零拒絕。各登 20 萬至多一案提交。RULE 以已凍結的規則結果比對

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12742"}
  @L12742 @offset @decision
  Scenario: L12742 尚未支付 10 萬改判 6 萬
    Given 尚未支付 10 萬改判 6 萬
    When 檢查債權順位與未付沖減、覆核分權與逐項准駁
    Then 應沖減 4 萬，不得用虛構追收代替。若已付 8 萬，沖減 2 萬及追收 2 萬。實收超過應收拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12743"}
  @L12743 @ratio @split
  Scenario: L12743 總額 100 萬不變，兩人各 50 萬改為 30 萬與 70 萬
    Given 總額 100 萬不變，兩人各 50 萬改為 30 萬與 70 萬
    When 檢查順位、比例及尾差、新舊受益權、分期及守恆
    Then A 的沖減或追收 20 萬，B 新增分配 20 萬。只記零總差額而未分別處理拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12744"}
  @L12744 @pay
  Scenario: L12744 分配 10 萬同時發出不同鍵各 8 萬
    Given 分配 10 萬同時發出不同鍵各 8 萬
    When 檢查預占、超付及重送
    Then 最多一筆提交，餘額 2 萬。失敗可重付。實付與在途不可重扣，未授權的代領拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12745"}
  @L12745 @dis @inst
  Scenario: L12745 4 月部分復工、7 月停付、9 月恢復
    Given 4 月部分復工、7 月停付、9 月恢復
    When 檢查失能程度、持續期間及復工、分期存續與停付
    Then 七月歸屬期款拒絕，六月歸屬七月支付可接受。未按規定建期間由服務攔截

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12746"}
  @L12746 @reserve
  Scenario: L12746 同日兩筆準備金互沖、改寫案件幣別、封存後追加採信
    Given 同日兩筆準備金互沖、改寫案件幣別、封存後追加採信
    When 檢查準備金授權及整批回報
    Then 拒絕。尚有準備金、未結調查、漏審、待付或在途金額不得最終結案

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12747"}
  @L12747 @review @decision
  Scenario: L12747 原理賠決定被申覆
    Given 原理賠決定被申覆
    When 檢查申覆與送達責任、覆核分權與逐項准駁
    Then 重開已結案件與審理單元後再立案，申覆須指向同一審理單元的原理賠決定，缺終結結果不得結清

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12755"}
  @L12755 @item @surgery
  Scenario: L12755 同一項次三次手術只認領兩次，或兩位求償人只處理一位
    Given 同一項次三次手術只認領兩次，或兩位求償人只處理一位
    When 檢查漏審及錯派、同場同部位與限次
    Then 未認領鍵仍在待辦，不能結案。相同鍵重送不得重複建立審理單元。服務檢查來源清單沒有缺列

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12756"}
  @L12756 @item @event
  Scenario: L12756 同一份送件 A、B、C 只分派 A、B
    Given 同一份送件 A、B、C 只分派 A、B
    When 檢查漏審及錯派、事件時序與結案條件
    Then C 在未分派清單。分派 C 後若未比對，目的案仍不得結案。移轉須有目的案分派

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12757"}
  @L12757 @term @rule
  Scenario: L12757 加倍條款已終止，但嘗試採用含該條款的規則包
    Given 加倍條款已終止，但嘗試採用含該條款的規則包
    When 檢查效期邊界及追溯批改、規則語意與輸出
    Then 採用無效條款或漏列修改判斷均拒絕。服務驗證有效條款之間的優先序

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12758"}
  @L12758 @term @surgery @group
  Scenario: L12758 事故、手術、團險資格各有不同日期
    Given 事故、手術、團險資格各有不同日期
    When 檢查效期邊界及追溯批改、同場同部位與限次、個別成員資格與權益
    Then 分別查核效力、名冊與規則，同一用途不得重複 COVERAGE 或 GROUP

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12759"}
  @L12759 @limit @family
  Scenario: L12759 同方案 A、B 每人各 30 萬，另共用家庭 50 萬
    Given 同方案 A、B 每人各 30 萬，另共用家庭 50 萬
    When 檢查累計、跨年及併發限額、家庭或團體成員有效期
    Then A 不得扣 B 的額度。各用 26 萬時家庭上限應攔下第二筆

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12760"}
  @L12760 @limit @stay
  Scenario: L12760 跨年改判總額不變，或同次住院跨兩年度
    Given 跨年改判總額不變，或同次住院跨兩年度
    When 檢查累計、跨年及併發限額、住院合併條件與日數
    Then 舊期釋放、新期占用逐帳戶驗證。跨兩期各 4 晚及 2 晚合計 6 晚，RULE 依原件核對

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12761"}
  @L12761 @exp @med @item
  Scenario: L12761 同一收據拆成不同池、跨人、跨事故或未經申請
    Given 同一收據拆成不同池、跨人、跨事故或未經申請
    When 檢查原始支出、合法性及同池重複、就醫實際配對與混合分類、漏審及錯派
    Then 理算行無自由輸入池鍵，改由契約給付決定。無對應申請即拒絕。醫療分攤另查就醫者及事故

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12762"}
  @L12762 @settle @decision
  Scenario: L12762 核給 10 萬，試加 50 萬無授權款
    Given 核給 10 萬，試加 50 萬無授權款
    When 檢查結算快照與扣項授權、覆核分權與逐項准駁
    Then 拒絕。跨幣少匯、重用授權、負準備金及缺必要關卡亦拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12763"}
  @L12763 @recover @split
  Scenario: L12763 前後同一人均 10 萬，另建 5 萬補付及 5 萬追收
    Given 前後同一人均 10 萬，另建 5 萬補付及 5 萬追收
    When 檢查追回與更正區別、新舊受益權、分期及守恆
    Then 即使淨差為零仍拒絕。兩個不同受益人依法重分配另按各自差額核對

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12764"}
  @L12764 @inst @dis
  Scenario: L12764 先建全年期款，七月復工後申請支付七月舊期款
    Given 先建全年期款，七月復工後申請支付七月舊期款
    When 檢查分期存續與停付、失能程度、持續期間及復工
    Then 最新停付期或人工暫停時拒絕預占與實付。六月已取得權利仍依歸屬日判斷

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12765"}
  @L12765 @version @impact
  Scenario: L12765 查證資料後改、原始憑據逾期、承辦自行核決
    Given 查證資料後改、原始憑據逾期、承辦自行核決
    When 檢查當時可見性及完整重播、遲到資料與未曾採用的關聯
    Then 以封存事實包還原。新理算不得引用未來證據，缺來源、最後關卡未通過或自己授權均拒絕

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12766"}
  @L12766 @review @decision
  Scenario: L12766 申覆改判卻僅有舊核定、欠通知或豁免未執行
    Given 申覆改判卻僅有舊核定、欠通知或豁免未執行
    When 檢查申覆與送達責任、覆核分權與逐項准駁
    Then 缺新裁定、審查證據、通知或豁免執行證明時不可最終結案。維持原判則可用 UPHELD

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L12767"}
  @L12767 @incident @due
  Scenario: L12767 僅有理算金額而無事故或到期基礎
    Given 僅有理算金額而無事故或到期基礎
    When 檢查採用哪一版事故及多因、無事故到期及生存認定
    Then 拒絕核定。無事故的生存期滿案件使用契約到期事實

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L59"}
  @R59 @surgery @prior @source
  Scenario: R59 01 綜合住院 §12 2 3
    Given 01 綜合住院 §12 2 3
    When 比對條款結果並追查來源版本
    Then 82% 改為 58%，5,000 手術限額衍生的 30% 療養金從 1,230 改為 870。 若按核給額，DECISION 連到 D1 與新 D2。若須付訖，另驗 RECEIPT，不能逕用核准額。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L60"}
  @R60 @death @dis @received
  Scenario: R60 02 旅行業責任 §5
    Given 02 旅行業責任 §5
    When 比對條款結果並追查來源版本
    Then 死亡金 100，失能核給 30。受領 0、10、30 分別應付 100、90、70。第二筆撤銷回到 90，舊案仍為 70。 兩筆受領各一鍵。舊版明細和查詢範圍均可反查，無須改失能決定。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L61"}
  @R61 @dis @assess
  Scenario: R61 03 旅行業責任 §5
    Given 03 旅行業責任 §5
    When 比對條款結果並追查來源版本
    Then 合併失能額 70 減前失能 40，低於單獨 40 故取 40。80 減 30 則取 50。 FACT 與認定角色保存先前失能，擬制額為計算步驟。不得虛建付款。跨案件取證後於本案按判準認定。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L62"}
  @R62 @liab @split
  Scenario: R62 04 旅行業責任 §18
    Given 04 旅行業責任 §18
    When 比對條款結果並追查來源版本
    Then 限額 100，業者先賠 30。通常請求權人及業者上限為 70、30，另有不得扣除約定則為 100、0。 ADVANCE 加約定憑據。理算只定責任，權利分配另驗受款人，付款另行執行。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L63"}
  @R63 @share @scope
  Scenario: R63 05 憶心相守 §16
    Given 05 憶心相守 §16
    When 比對條款結果並追查來源版本
    Then 符合喪葬限額條件。模擬限額 100，先順位占 20，A 保額 60，補登同順位 B 保額 40，A 從 60 變 48，B 為 32。更正 B 較晚後為 60、20。 OTHER 查對象與保障類別。即使 B 未受償，也從新舊範圍命中 A。要保時間未明須按條款判斷同順位。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L64"}
  @R64 @stay @version @calc
  Scenario: R64 06 綜合住院 §13–14 2
    Given 06 綜合住院 §13–14 2
    When 比對條款結果並追查來源版本
    Then 日額 130，31 日得 4,160。符合增值為 4,992。恰滿 24 個月或補到 8 個月前另一事故且無其他適用事由則為 4,160。 FACT 依當事人、連續效期及查詢窗追舊就醫，即使尚未求償。保留重新起算與日額選擇依據。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L65"}
  @R65 @hold @limit
  Scenario: R65 07 全鑫 §12 2
    Given 07 全鑫 §12 2
    When 比對條款結果並追查來源版本
    Then 年限額 750,000，已付 730,000，未申請但應付 10,000，餘 10,000。過帳後仍餘 10,000，權利撤銷則餘 20,000。 HOLD 與 POSTING 分列。兩筆各 5,000 不得共同沖掉只有 5,000 的過帳。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L66"}
  @R66 @restore @version
  Scenario: R66 08 商火基本 §31
    Given 08 商火基本 §31
    When 比對條款結果並追查來源版本
    Then 100 先賠 40，第二次損失 80。復額 40 在事故前生效可賠 80，在事故後生效仍為 60。 AMOUNT 固定異動和保額種類。晚登錄也能追舊案。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L67"}
  @R67 @interest @refund @version
  Scenario: R67 09 綜合住院 §11
    Given 09 綜合住院 §11
    When 比對條款結果並追查來源版本
    Then 收齊文件後 15 日期限及可歸責條件分別認定。K2 才得知發生日早於 K1 的退匯。 K1 的計息原件保持不變。K2 只把相關分配交付重審，另核對本金區段及停息事由。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L68"}
  @R68 @exp @surgery @source
  Scenario: R68 10 全鑫 §8、§9 2 3 4
    Given 10 全鑫 §8、§9 2 3 4
    When 比對條款結果並追查來源版本
    Then 兩案住院都付 10,000。當日手術合格實支 20,000，自負額 15,000，限額 25,000。已依指定款次給付 X 時為 0，僅涵蓋另一日 Y 時為 5,000。 COVERED 連到具體事實及款次。依約另查實付。新決定更改 X、Y 涵蓋範圍，兩日的可能給付均重審。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L69"}
  @R69 @assess @dis @award
  Scenario: R69 11 憶心相守 §14–15 2
    Given 11 憶心相守 §14–15 2
    When 比對條款結果並追查來源版本
    Then 保額百萬，第二年符合輕度為 5 萬。中重度持續 90 日屆滿仍生存且第 2 年後，繳費期內 100 萬，屆滿後 105 萬。 診斷與認定分開，基準日、資格區間、保額及契約效力各自存證，不預設扣輕度金。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L70"}
  @R70 @stay @period
  Scenario: R70 12 綜合住院、全鑫 2
    Given 12 綜合住院、全鑫 2
    When 比對條款結果並追查來源版本
    Then 同病出院第 10 天換院，綜合住院合併，全鑫要求同院。 同一事實可對應兩個條款群組，查核各自指到當次採用群組。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L71"}
  @R71 @surgery @limit
  Scenario: R71 13 全鑫 §9–10 2
    Given 13 全鑫 §9–10 2
    When 比對條款結果並追查來源版本
    Then 同場同部位只賠一項。已有 5 次可審第 6 次，已有 6 次不能再給。 部位及場次走 FACT。互斥由規則判斷，有選擇權才記選擇。次數沿用額度帳戶。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L72"}
  @R72 @exp @other @ded
  Scenario: R72 14 全鑫 §7 2 3
    Given 14 全鑫 §7 2 3
    When 比對條款結果並追查來源版本
    Then 合格房費 2,800，自負額 1,000，他保正本已賠 1,600，限額 3,000。取大扣抵得 1,200，他保不列入則 1,800。 他保實支沿用付款與收據行。未付投保資料不能充作付款。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L73"}
  @R73 @period @ded @loss
  Scenario: R73 15 商火地震 §2
    Given 15 商火地震 §2
    When 比對條款結果並追查來源版本
    Then 損失 60 與 40，比例 80%，自負額 10，相隔 71 小時合併為 70，73 小時分開為 60。 依條款分組後先乘比例再扣自負額，重建受改變的兩組成員。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L74"}
  @R74 @loss @limit @calc
  Scenario: R74 16 商火租金 §5–7
    Given 16 商火租金 §5–7
    When 比對條款結果並追查來源版本
    Then 已處理期間限制的租損 85，復原費 30，減損 20，費用至多 20，合計因限額收斂為 100。 分存兩項證明、計算步驟及共用額度。不得擅定兩項分攤順位。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L867"}
  @R867 @prior @source
  Scenario: R867 百分比衍生給付
    Given 百分比衍生給付
    When 依原反證逐項審查並核對處置
    Then 規則引擎為決定比例、基礎、上限、扣抵、四捨五入，資料庫、領域服務應負責為保存輸入來源、結果、版本及下游關聯，處置為採用本稿的核給明細。將來源依賴從四種協調模式解開。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L868"}
  @R868 @pet
  Scenario: R868 物件型寵物醫療
    Given 物件型寵物醫療
    When 依原反證逐項審查並核對處置
    Then 受診者依就醫版本核對承保物件及證據

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L869"}
  @R869 @mort
  Scenario: R869 抵押權優先
    Given 抵押權優先
    When 依原反證逐項審查並核對處置
    Then 規則引擎為代繳資格、通知期限及順位演算，資料庫、領域服務應負責為核對核定權利、分配行與實付沖抵。抵押權人兼具其他受益權時保留各權利來源，處置為mortgage_check15 拆開。另需權利至分配、付款行的沖抵關係。單靠引擎無法防止分錯人。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L870"}
  @R870 @fx @exp
  Scenario: R870 跨幣實支
    Given 跨幣實支
    When 依原反證逐項審查並核對處置
    Then 逐分攤轉案件幣，原幣分開守恆

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L871"}
  @R871 @other @impact
  Scenario: R871 他保異動漏列
    Given 他保異動漏列
    When 依原反證逐項審查並核對處置
    Then 規則引擎為重算受影響利益，資料庫、領域服務應負責為追查歷版與新版收據行的聯集，涵蓋只提出申請的單元，並記錄每行的待查結果，處置為改 v_impacted_units23 的申請行分支。新設來源紀錄不會自動補齊這段。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L872"}
  @R872 @surgery
  Scenario: R872 手術必要資料
    Given 手術必要資料
    When 依原反證逐項審查並核對處置
    Then 規則引擎為按條款宣告所需部位及場次，未知時補件，資料庫、領域服務應負責為保留對應處置版本與就醫，確保已採用資料不變，處置為session_check15 保留歸屬檢查。不得一律要求所有醫療處置都有部位。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L873"}
  @R873 @interest @refund
  Scenario: R873 退匯與利息重現
    Given 退匯與利息重現
    When 依原反證逐項審查並核對處置
    Then 規則引擎為決定是否起息、歸責、利率、天數，資料庫、領域服務應負責為銀行退回日、系統登錄時刻分開，利息計算須固定採用的退匯行，處置為payment_returns 與 late_interest_calculations 採本稿計息來源表，舊檢核待整合。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_engine_review.md#L874"}
  @R874 @hold
  Scenario: R874 未申請額度占用
    Given 未申請額度占用
    When 依原反證逐項審查並核對處置
    Then 規則引擎為判斷哪項權利、何時占用多少，資料庫、領域服務應負責為保留轉入過帳的分攤數量、同帳戶及上限，防重複釋放，處置為check_holds13 要核對逐筆沖抵。不可僅檢查存在正額過帳。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L22"}
  @D22 @rule @ded
  Scenario: D22 計劃 1 自負額 15,000
    Given 計劃 1 自負額 15,000
    When 依 UNIQUE 規則比對 deductible 的 p1
    Then 順位 10 引用結果 d1

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L23"}
  @D23 @rule @ded
  Scenario: D23 計劃 2 自負額 20,000
    Given 計劃 2 自負額 20,000
    When 依 UNIQUE 規則比對 deductible 的 p2
    Then 順位 20 引用結果 d2

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L24"}
  @D24 @rule @source
  Scenario: D24 同日門診手術已依第 8 條第 3 項第 8 或 9 款給付
    Given 同日門診手術已依第 8 條第 3 項第 8 或 9 款給付
    When 依 FIRST 規則比對 screen 的 already
    Then 順位 10 引用結果 duplicate

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L25"}
  @D25 @rule @limit
  Scenario: D25 該保單年度已給付六次
    Given 該保單年度已給付六次
    When 依 FIRST 規則比對 screen 的 full
    Then 順位 20 引用結果 exhausted

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L26"}
  @D26 @rule
  Scenario: D26 進入金額試算
    Given 進入金額試算
    When 依 FIRST 規則比對 screen 的 always
    Then 順位 30 引用結果 ok

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L27"}
  @D27 @rule @plan
  Scenario: D27 計劃必須先命中有效自負額
    Given 計劃必須先命中有效自負額
    When 依 UNIQUE 規則比對 reason 的 known_plan
    Then 順位 10 引用結果 screen

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L28"}
  @D28 @rule @calc
  Scenario: D28 取經扣抵且受限額限制的金額
    Given 取經扣抵且受限額限制的金額
    When 依 FIRST 規則比對 amount 的 allowed
    Then 順位 10 引用結果 positive

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L29"}
  @D29 @rule @calc
  Scenario: D29 前置限制命中，這個片段給付零元
    Given 前置限制命中，這個片段給付零元
    When 依 FIRST 規則比對 amount 的 always
    Then 順位 20 引用結果 zero

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L1193"}
  @D1193 @rule @surgery @source
  Scenario: D1193 OUTPATIENT 全鑫第 8、9 條
    Given OUTPATIENT 全鑫第 8、9 條
    When 依模型與條款片段逐項審查並核對實際試算結果
    Then 符合 8.3.9 的同日給付得 0。只移除該款次設定、原始付款不動，得 5,000。刪光來源設定停止。年度同案重複行不重算。未知計劃即使次數已滿仍停止

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L1194"}
  @D1194 @rule @surgery
  Scenario: D1194 RATE、SURGERY 綜合住院第 12 條及附表
    Given RATE、SURGERY 綜合住院第 12 條及附表
    When 依模型與條款片段逐項審查並核對實際試算結果
    Then 闌尾及膽囊切除上限比例 58%、82%，療養金 870、1,230。膽囊手術實支降為 2,000 則為 600。假設以本次依約算出的手術給付為基礎

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L1195"}
  @D1195 @rule @stay
  Scenario: D1195 READMIT 全鑫第 11 條
    Given READMIT 全鑫第 11 條
    When 依模型與條款片段逐項審查並核對實際試算結果
    Then 假定同病且日期正序，同院 14 日合併、15 日不合併，換院第 10 日不合併

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L1196"}
  @D1196 @rule @received @death
  Scenario: D1196 DEATH 旅行業責任參考條款第 5 條
    Given DEATH 旅行業責任參考條款第 5 條
    When 依模型與條款片段逐項審查並核對實際試算結果
    Then 單位化死亡金 100，受領 0、10、10 加 20 時分別為 100、90、70，其他人受領排除

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L1197"}
  @D1197 @rule @share
  Scenario: D1197 SHARE 憶心相守第 16 條
    Given SHARE 憶心相守第 16 條
    When 依模型與條款片段逐項審查並核對實際試算結果
    Then 餘額 80，A 保額 60。B 保額 40 從未出現、同時要保、較晚要保時，A 分別為 60、48、60。未測要保時間不詳及超額退費

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/claims_rule_definitions.md#L1198"}
  @D1198 @rule @loss @ded
  Scenario: D1198 QUAKE、NET 商火地震附加條款第 2 條
    Given QUAKE、NET 商火地震附加條款第 2 條
    When 依模型與條款片段逐項審查並核對實際試算結果
    Then 損失 60、40，比例 80%，自負額 10。間隔 71 小時得 70，73 小時得 60。套示範批註後 71 小時得 60。未授權與同順位衝突均擋下

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L21"}
  @A21 @surgery @source
  Scenario: A21 原案
    Given 原案
    When 依時點逐項審查並核對ERD 應留下的關係
    Then 手術金與療養金為膽囊切除術 82%，手術金 4,100，療養金 1,230，ERD 應留下的關係為療養理算 B1 的 SURGERY_AWARD 第 1 行指向已封存決定 D1，步驟採同一行計算 30%，另驗上限 1,500。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L22"}
  @A22 @surgery @source @impact
  Scenario: A22 更正
    Given 更正
    When 依時點逐項審查並核對ERD 應留下的關係
    Then 手術金與療養金為更正為闌尾切除術 58%，手術金 2,900，療養金 870，ERD 應留下的關係為由 D1 反查 B1。新理算 B2 引用 D2，差額 −360。原 B1 仍應重現 1,230。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L23"}
  @A23 @surgery @source
  Scenario: A23 錯接測試
    Given 錯接測試
    When 依時點逐項審查並核對ERD 應留下的關係
    Then 手術金與療養金為換成另一位被保險人相同金額的封存決定 D9，ERD 應留下的關係為三組來源外鍵仍可成立。封存服務須依對象、承保項目、事故及規則版退回。只比金額會漏。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L33"}
  @A33 @received @death
  Scenario: A33 死亡金 100，失能核定 30，確認尚未受領
    Given 死亡金 100，失能核定 30，確認尚未受領
    When 扣除已受領額
    Then 死亡給付 100

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L34"}
  @A34 @received @death
  Scenario: A34 死亡金 100，失能核定 30，第一筆 10
    Given 死亡金 100，失能核定 30，第一筆 10
    When 扣除已受領額
    Then 死亡給付 90

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L35"}
  @A35 @received @death
  Scenario: A35 死亡金 100，失能核定 30，第一筆 10、第二筆 20
    Given 死亡金 100，失能核定 30，第一筆 10、第二筆 20
    When 扣除已受領額
    Then 死亡給付 70

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L63"}
  @A63 @scope @share
  Scenario: A63 K1
    Given K1
    When 依得知時間逐項審查並核對應能追到的對象
    Then 當時掌握的契約為先順位及 A，A 的結果為60，應能追到的對象為原理算 A1、已查詢的被保險人及保障範圍。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L64"}
  @A64 @scope @share @impact
  Scenario: A64 K2
    Given K2
    When 依得知時間逐項審查並核對應能追到的對象
    Then 當時掌握的契約為補登原已存在的 B，未付款，A 的結果為48，應能追到的對象為A1 應重審。餘額 80 按 60 比 40 分攤，B 為 32。重播 A1 仍為 60。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L65"}
  @A65 @scope @share @version
  Scenario: A65 K3
    Given K3
    When 依得知時間逐項審查並核對應能追到的對象
    Then 當時掌握的契約為更正要保書，確知 B 晚於 A，A 的結果為60，應能追到的對象為反查採用舊 B 的 A2。A 先取 60，B 只剩 20。不得將兩版 B 各納入一次。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L109"}
  @A109 @source @surgery
  Scenario: A109 已按第 9 款給付當日手術 X
    Given 已按第 9 款給付當日手術 X
    When 檢查同日門診手術重複給付
    Then 金額 0

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L110"}
  @A110 @source @surgery
  Scenario: A110 給付其他符合條件的費用，未給付當日手術 X
    Given 給付其他符合條件的費用，未給付當日手術 X
    When 檢查同日門診手術重複給付
    Then 金額 5,000

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L122"}
  @A122 @assess @dis @award
  Scenario: A122 11 憶心相守第 2 條、第 14、15 條
    Given 11 憶心相守第 2 條、第 14、15 條
    When 依案號與原文逐項審查並核對資料庫及引擎分工
    Then 反驗結果為保額固定 100 萬。第 2 保單年度首次符合輕度條件，領 5 萬且限一次。其後符合中重度，連續 90 日、屆滿仍生存，屆滿時已過繳費期間且為第 2 年度以後，給付 105 萬。若仍在繳費期內則 100 萬。條文未要求再扣輕度的 5 萬。，資料庫及引擎分工為基準日與條款、資格期間、理算採用範圍可區分診斷日、屆滿日及用額時點。連續性、中斷及資格由引擎判斷。第 15 條給付後的契約終止要另驗效力異動，不能只改疾病事實。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L123"}
  @A123 @stay @period
  Scenario: A123 12 綜合住院同一次事故與全鑫第 11 條
    Given 12 綜合住院同一次事故與全鑫第 11 條
    When 依案號與原文逐項審查並核對資料庫及引擎分工
    Then 反驗結果為同病、出院後第 10 天轉到另一家醫院住院。前者合併，後者欠缺同院條件。改為同院則兩者皆合併。，資料庫及引擎分工為沿用依條款版建立的事故群組及成員。同一對就醫事實可有不同分組。若一理算有多群組，查核要能指明採哪一組。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L124"}
  @A124 @surgery @limit
  Scenario: A124 13 全鑫第 9、10 條及相互限制
    Given 13 全鑫第 9、10 條及相互限制
    When 依案號與原文逐項審查並核對資料庫及引擎分工
    Then 反驗結果為同場同部位門診手術及特定處置只給一項。不同部位時該互斥條件不成立，仍要各驗資格。門診手術同年度已有 5 次可驗第 6 次，已有 6 次不能再給第 7 次。，資料庫及引擎分工為場次與部位、額度帳戶可沿用。條文未決定一律給較高者或由申請人選擇。有實際選擇權才記選擇紀錄。過去次數用帳戶歷史，保留禁止同項自我依賴的檢查。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L125"}
  @A125 @exp @other @ded
  Scenario: A125 14 全鑫第 7 條、附表及第 12 條排除
    Given 14 全鑫第 7 條、附表及第 12 條排除
    When 依案號與原文逐項審查並核對資料庫及引擎分工
    Then 反驗結果為健保身分、一天合格房費 2,800，符合原收據扣抵的他保給付 1,600，自負額 1,000，限額 3,000。按第 7 條取較大者，結果為 1,200。若該筆改認不屬應扣他保，則為 1,800。相同已付部分不能重扣。，資料庫及引擎分工為使用他保付款與收據行及原件佐證。引擎判斷應否列入、取大及上限。無須設置商品專用的取大欄。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L126"}
  @A126 @period @ded @loss
  Scenario: A126 15 商火地震附加條款第 2 條
    Given 15 商火地震附加條款第 2 條
    When 依案號與原文逐項審查並核對資料庫及引擎分工
    Then 反驗結果為兩次地震損失 60、40，適用比例 80%，每事故自負額 10。相隔 71 小時，合併後得 70。若更正為 73 小時，分開得 38 加 22，共 60。，資料庫及引擎分工為先依條款分組再按比例，最後扣自負額。步驟與運算元可表達。更正時重建兩邊的群組成員，舊群組保留。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_engine_clause_audit.md#L127"}
  @A127 @loss @limit @calc
  Scenario: A127 16 商火租金損失附加條款第 5 至 7 條
    Given 16 商火租金損失附加條款第 5 至 7 條
    When 依案號與原文逐項審查並核對資料庫及引擎分工
    Then 反驗結果為已處理自負日數及月限額的租金損失 85，必要合理復原費 30，減少損失 20。費用先受限為 20，合計 105 再受保額 100 限制。，資料庫及引擎分工為費用及減少的損失分別存證，規則計算兩道上限。若拆成兩個獨立審理單元，要共用額度並驗總額。條文未指定先削減哪項，不能直接認定必分為 85、15。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L13"}
  @X13 @rule @source
  Scenario: X13 兩款都允許，來源為 8.3.9
    Given 兩款都允許，來源為 8.3.9
    When 以原始定義及完整來源執行
    Then 0

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L14"}
  @X14 @rule @source
  Scenario: X14 移除 8.3.9，僅留 8.3.8，原始事實不變
    Given 移除 8.3.9，僅留 8.3.8，原始事實不變
    When 以原始定義及完整來源執行
    Then 5,000

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L15"}
  @X15 @rule @source
  Scenario: X15 刪除全部來源定義
    Given 刪除全部來源定義
    When 以原始定義及完整來源執行
    Then 報缺少來源定義

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L16"}
  @X16 @rule @scope
  Scenario: X16 有完整查詢且查無付款
    Given 有完整查詢且查無付款
    When 以原始定義及完整來源執行
    Then 5,000

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L17"}
  @X17 @rule @scope
  Scenario: X17 未取得付款清單且需判定重複給付
    Given 未取得付款清單且需判定重複給付
    When 以原始定義及完整來源執行
    Then 報缺值

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L29"}
  @X29 @rule @dis
  Scenario: X29 DISABILITY 旅行業責任第 5 條
    Given DISABILITY 旅行業責任第 5 條
    When 依模型與條款逐項審查並核對邊界
    Then 列數為19，判斷與實測為合併額扣先前失能後與單獨額取大，兩例為 40、50，邊界為既有運算可算。給定三筆附表額，未解決同手足多失能分組。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L30"}
  @X30 @rule @loss
  Scenario: X30 RENT 租金損失第 7 條
    Given RENT 租金損失第 7 條
    When 依模型與條款逐項審查並核對邊界
    Then 列數為31，判斷與實測為必要費用 30、減損 20、限額 100。租損 85、60 時得到 100、80，邊界為既有 SUB 可模擬加法。依賴負中間值，建議提供 ADD。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L31"}
  @X31 @rule @surgery
  Scenario: X31 PAIR 全鑫同次同部位
    Given PAIR 全鑫同次同部位
    When 依模型與條款逐項審查並核對邊界
    Then 列數為35，判斷與實測為同次同部位、同次不同部位、不同次同部位，分別傳回 1、2、2，邊界為巢狀 FIRST 可表達單一配對，2 僅表示這條限制沒有排除第二項。不能推論兩者都應賠。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L32"}
  @X32 @rule @surgery
  Scenario: X32 RATE 綜合住院附表二
    Given RATE 綜合住院附表二
    When 依模型與條款逐項審查並核對邊界
    Then 列數為27，判斷與實測為以兩筆手術代碼進 UNIQUE，取回 58%、82%，邊界為現有決策列足以查小型表。代碼為示意，只取兩列。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L33"}
  @X33 @rule @surgery
  Scenario: X33 SURGERY 綜合住院第 12 條、附表一
    Given SURGERY 綜合住院第 12 條、附表一
    When 依模型與條款逐項審查並核對邊界
    Then 列數為51，判斷與實測為原例找不到 MUL。僅在記憶體補上乘法後，療養金為 870、1,230、600，邊界為單一手術，假設依算得的手術給付作基礎，未觸及住院總限額。若應以實際支付為準，須另取支付事實。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L34"}
  @X34 @rule @stay
  Scenario: X34 READMIT 全鑫第 11 條
    Given READMIT 全鑫第 11 條
    When 依模型與條款逐項審查並核對邊界
    Then 列數為35，判斷與實測為原例找不到 DAYS。補入日期差後，同院間隔 14、15 天分別合併、不合併，換院 10 天不合併，邊界為已確認同病、日期順序及效期。尚未驗多段住院的傳遞及契約屆滿例外。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L42"}
  @X42 @rule @received
  Scenario: X42 旅行業責任第 5 條
    Given 旅行業責任第 5 條
    When 依條款逐項審查並核對現行限制
    Then 從明細推得的結果為死亡額 100。同日只領 10，餘 90。同日分領 10、20，餘 70。，現行限制為兩組 DATE_SET 完全相同。投影至日期後，任何下游運算都無法分辨。要保留分項識別、受領人、金額與日期。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L43"}
  @X43 @rule @share
  Scenario: X43 憶心相守第 16 條
    Given 憶心相守第 16 條
    When 依條款逐項審查並核對現行限制
    Then 從明細推得的結果為假設適用喪葬上限，先順位已占 20、餘 80。A 保額 60，晚到同順位 B 保額 40，A 從 60 改為 48。，現行限制為要對多契約依要保時間分組，扣除先順位，再按同組保額分攤。單一 PRIOR_TOTAL 或 SHARE 會把判斷移給提供者。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_rule_expressiveness_v0_1_6.md#L44"}
  @X44 @rule @loss
  Scenario: X44 商火地震附加條款第 2 條
    Given 商火地震附加條款第 2 條
    When 依條款逐項審查並核對現行限制
    Then 從明細推得的結果為損失 60、40，比例 80%，自負額 10。相隔 71 小時合計 70，73 小時合計 60。，現行限制為DATE 不足以判斷小時，還需時間戳、事故分組、組內加總與逐組扣減。三次以上的視窗錨點須先取得條款解釋。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L15"}
  @P15 @stay @period
  Scenario: P15 01 L 第十一條／H 同一次事故
    Given 01 L 第十一條／H 同一次事故
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為同病出院後第 14 日跨院再住，兩次均在效期內。L 不符合本條同院合併，H 合併。改為同院兩者都合併。改為第 15 日兩者均不依此規則合併。，對照與裁定為完整支援。兩筆 medical_encounters 保存院所與日期。按條款版本建群，分別由 run_event_groups 採用。院所更正可用 h_medical_encounters，舊群組保留。不得改寫共用事故去強迫兩約同判。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L16"}
  @P16 @surgery @version
  Scenario: P16 02 H 第十二條／每單位限額／手術表
    Given 02 H 第十二條／每單位限額／手術表
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為一單位，費用充分。假設醫療資料已認定同次同位置多器官，58% 與 82% 取高，給 4,100。更正為分兩次手術，分計 2,900＋4,100＝7,000。，對照與裁定為部分支援。能記初始場次與部位，無法依原處置鍵改掛場次並保全逐版歸屬。見 D2。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L17"}
  @P17 @surgery @source
  Scenario: P17 03 H 第十二條第七款
    Given 03 H 第十二條第七款
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為承接 02，單一 82% 手術給 4,100，手術出院療養金為 1,230。若此手術更正為 58%，分別為 2,900 及 870，兩項差額為 −1,200 及 −360。，對照與裁定為完整支援，限已建立實際引用。benefit_dependencies 定義依賴，calculation_prior_awards 指向原決定，PRIOR 邊由原項目到療養金。不能只靠商品定義推定某次採用。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L18"}
  @P18 @exp @other
  Scenario: P18 04 L 第七條／第十二條／計畫一
    Given 04 L 第七條／第十二條／計畫一
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為健保身分、一天、合格病房費 2,800，無其他扣項。初算 1,800。首次補報同一收據正本已實支給付 1,600 後應重算為 1,200。，對照與裁定為部分支援。他保給付及收據行可存，首報追查漏列，且收據行與採用金額未自動對齊。見 D1、D4。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L19"}
  @P19 @dis @assess
  Scenario: P19 05 M 認定與免責／第十四、十五條
    Given 05 M 認定與免責／第十四、十五條
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為第二年度以後，輕度初次符合、生存且保額 100 萬，給 5 萬一次。後續符合中重度，已繳費期滿，持續滿 90 日仍生存，屆滿保額仍為 100 萬，給 105 萬。第 89 日中斷則本次未達門檻。，對照與裁定為完整支援，限兩次認定與給付基礎。assessment_results 存 CDR 整體值，assessment_relations 區分進展與更正，qualification_intervals、run_qualifications、survival_checks、run_basis_dates 保存不同時點。終止另測 06。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L20"}
  @P20 @dis @term
  Scenario: P20 06 M 中重度給付後終止
    Given 06 M 中重度給付後終止
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為只核定未付款時不得把核定當付款。完成給付後，查出因這筆給付而終止之契約下全部受影響保障。，對照與裁定為部分支援。payout_effects 可連實付與逐保障效力。驗證僅及同保單等條件，未見足以確認應終止集合已全部入帳的關聯。不能假設同單所有附約一律同時終止。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L21"}
  @P21 @pet
  Scenario: P21 07 P 第十八至二十條
    Given 07 P 第十八至二十條
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為同一飼主兩隻寵物。甲同日不同疾病合併，乙同日就診不得進甲的限額。甲同病第 14 日於另一指定院再診仍須合併。，對照與裁定為部分支援。risk_objects 可用種類和晶片號辨識標的，claim_review_units 有 subject_id。但 medical_encounters 經 incident_parties 指向 party，未直接識別受診動物。事故群可間接分開，無法只靠同一飼主同事故的就醫列驗證動物歸屬。見 D5。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L22"}
  @P22 @mort
  Scenario: P22 08 B 第一至五條
    Given 08 B 第一至五條
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為保險金 100、債權 60。資格有效時抵押權人 60、被保險人 40。保費未清且未代繳時不得逕用優先權。通知後第 15 日代繳恢復例外，第 16 日不適用該例外。，對照與裁定為部分支援。priority_settlements 可記分配。check_priority13 核對標的及權利上限，未強制優先用足。沒有把該通知與特定代繳事實連成資格鏈。見 D6。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L23"}
  @P23 @loss @limit
  Scenario: P23 09 F 第五至七條
    Given 09 F 第五至七條
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為無特約，週四開始，週末停工。至次週三為五個工作天，給 0。次週四第六天合格損失 12 萬，當日減損 2 萬且無其他調整，剩 10 萬。契約於週三屆滿不當然截斷。，對照與裁定為部分支援。incident_windows、calculation_segments、calculation_steps 可留區間與運算。deductible_accounts 與 run_deductibles 連到金額分項，缺採用的工作曆版本與逐日工作狀態。試將週一改為休業日，週四改為第五日，應回到 0。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L24"}
  @P24 @obj @loss
  Scenario: P24 10 A 第十二條
    Given 10 A 第十二條
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為未滿一月、保額 100 萬、可修。折後 92 萬。修費 689,999 未達門檻，690,000 達門檻。現金方案繳銷後 92 萬免自負額，修復方案須扣自負額及回勘。，對照與裁定為部分支援。選擇與證據、互斥檢核 可表達二選一。處分權取得、繳銷及回勘仍須逐一對照標的與實付。核賠決定、給付後終止不能混同。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L25"}
  @P25 @refund @interest
  Scenario: P25 11 H 第十一條／付款驗收例
    Given 11 H 第十一條／付款驗收例
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為已收齊文件後依約定期限及歸責計息。另設銀行單筆付甲 60、只退 20。乙實收 40。改判甲 42、乙 28，甲應補 2、乙溢付 12。，對照與裁定為無法支援單筆部分退匯。利息可分項分段，但若本金實付被整筆消除，不能據此正確確認待重算本金。銀行情境為工程反例，未將它當作條款要求。見 D3。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_counterexamples.md#L26"}
  @P26 @other @impact
  Scenario: P26 12 L 他保給付／跨案更正
    Given 12 L 他保給付／跨案更正
    When 依編號與條款逐項審查並核對對照與裁定
    Then 輸入與預期結果為同一外部給付由 1,600 更正為 1,100，04 的結果由 1,200 改為 1,700。直接採用舊版的 A 與引用 A 的另一案 B 都應複查。無任何關聯的第三張保單 C 不應因本事件入列。，對照與裁定為部分支援。有舊版採用時 OTHER 可命中 A 並經 PRIOR 到 B，但不能直接用 OTHER 鍵建立 change_reviews 的複查原因。見 D1。

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_PR28_revalidation.md#L13"}
  @V13 @other @impact
  Scenario: V13 D1 他保追查，歷史反例為更正移除舊行時，僅有申請關聯的舊單元可能遺漏
    Given D1 他保追查，歷史反例為更正移除舊行時，僅有申請關聯的舊單元可能遺漏
    When 在現行模型追查該反例
    Then 保留原能力「首報可按費用行命中，無命中可待查，直接命中可連回複查」，並檢查歷史缺口是否仍可重現

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_PR28_revalidation.md#L14"}
  @V14 @surgery @source
  Scenario: V14 D2 手術更正，歷史反例為缺場次或部位未必被擋，從屬百分比給付也無法正確連回來源
    Given D2 手術更正，歷史反例為缺場次或部位未必被擋，從屬百分比給付也無法正確連回來源
    When 在現行模型追查該反例
    Then 保留原能力「原處置鍵可保留兩個版本的場次與側別」，並檢查歷史缺口是否仍可重現

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_PR28_revalidation.md#L15"}
  @V15 @refund @interest
  Scenario: V15 D3 部分退匯，歷史反例為退回生效日與公司得知時間無法區分，舊利息計算未固定退匯集合
    Given D3 部分退匯，歷史反例為退回生效日與公司得知時間無法區分，舊利息計算未固定退匯集合
    When 在現行模型追查該反例
    Then 保留原能力「同一付款退 15 再退 5，可保留實付 40，按行追查」，並檢查歷史缺口是否仍可重現

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_PR28_revalidation.md#L16"}
  @V16 @exp @fx
  Scenario: V16 D4 費用歸屬，歷史反例為實支上限仍比較原幣數字與案件幣金額
    Given D4 費用歸屬，歷史反例為實支上限仍比較原幣數字與案件幣金額
    When 在現行模型追查該反例
    Then 保留原能力「複合外鍵可擋收據行串錯，分項可分幣」，並檢查歷史缺口是否仍可重現

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_PR28_revalidation.md#L17"}
  @V17 @pet @med
  Scenario: V17 D5 受診標的，歷史反例為舊核賠檢核仍拒絕一般物件型寵物費用及醫療認定
    Given D5 受診標的，歷史反例為舊核賠檢核仍拒絕一般物件型寵物費用及醫療認定
    When 在現行模型追查該反例
    Then 保留原能力「就醫版本可連承保物件、證據與審理單元」，並檢查歷史缺口是否仍可重現

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_PR28_revalidation.md#L18"}
  @V18 @mort @pay
  Scenario: V18 D6 抵押權，歷史反例為優先額正確仍可分錯受款人，付款和證明未分到債權
    Given D6 抵押權，歷史反例為優先額正確仍可分錯受款人，付款和證明未分到債權
    When 在現行模型追查該反例
    Then 保留原能力「已登錄債權可按期限和順位計算優先額」，並檢查歷史缺口是否仍可重現

  # {"scope": "IL", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_PR28_revalidation.md#L100"}
  @V100 @dis @term @pay
  Scenario: V100 憶心相守第十五條
    Given 憶心相守第十五條
    When 依條款逐項審查並核對反證及判定
    Then 給付後終止。實付效果檢查驗證來源有正額本金、保障在同一保單，不能證明條款所定全部應終止保障已處理。分次付款更要明訂判定時點。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_PR28_revalidation.md#L101"}
  @V101 @loss @calc
  Scenario: V101 製造業營業中斷第五至七條
    Given 製造業營業中斷第五至七條
    When 依條款逐項審查並核對反證及判定
    Then 連續五個工作天與五個日曆天不同。工作曆更正把第六工作日變第五日，若該日合格損失扣除減損後為 10 萬，應改為 0。仍須保留採用的工作曆、日別依據及外部版本。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/8ccc311a23135f1a666e01eac5b5c225a049d3f2/acceptance/v0_1_9/claims_v0_1_5_PR28_revalidation.md#L102"}
  @V102 @obj @loss @elect
  Scenario: V102 營業用電動車第十二條
    Given 營業用電動車第十二條
    When 依條款逐項審查並核對反證及判定
    Then 保額 100 萬、未滿一個月，折後 92 萬。修費 689,999 與 690,000 分別在門檻下及門檻上。選擇方案後，仍須核對現金方案繳銷證明或修復方案回勘、付款及終止順序。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1401"}
  @I1401 @policy
  Scenario: I1401 哪張保單
    Given 哪張保單
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then policies.policy_id 是固定 UUID 主鍵。policy_no 為文字唯一鍵，保留前導零。此設計假設單一發號範圍。多家保險人可能重號時，應於匯入前分區或改用保險人加保單號碼的複合唯一鍵。lock_version 只控制並行更新

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1402"}
  @I1402 @policy @term
  Scenario: I1402 誰在當時擔任契約角色
    Given 誰在當時擔任契約角色
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then policy_roles 依保單、主體、角色挑選基準日以前且截止時已知的最新生效點，同日取最後登錄，再判斷 is_active。變更要保人時同交易解除舊角色並登錄新角色

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1403"}
  @I1403 @policy
  Scenario: I1403 投保哪一項
    Given 投保哪一項
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then coverage_no 在保單內唯一。同一商品可投保多次，每次建立獨立 coverage_id。coverage_effectivity 處理生效、停效、復效及終止，coverage_relations 維護主附約與批單關係

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1404"}
  @I1404 @term @policy
  Scenario: I1404 哪一版條文
    Given 哪一版條文
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then clauses 管理條款識別，clause_versions 指向不可變條文原件。先登錄該版給付種類，再由 coverage_clauses 記錄個別承保項目採用的期間及批改證明。已引用的版本不得補掛給付。商品發行新版不自動變更舊契約

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1405"}
  @I1405 @policy @item
  Scenario: I1405 哪個項目可給付
    Given 哪個項目可給付
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then coverage_benefits 指定給付項次、主給付條款及種類。核給時必須由當期同一條款版本的 clause_benefits 支持該種類。benefit_rules 依商品與條款給付定義規則，v_coverage_rules 將規則候選對應到契約項次。benefit_criteria 依規則版本選取判準，條款修訂時另建對應規則。其他附加或限制條款一併固定，條款服務判讀適用性與優先順序

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1406"}
  @I1406 @term @award
  Scenario: I1406 哪筆約定金額
    Given 哪筆約定金額
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then coverage_terms 的範圍由承保項目及選填的條款、承保對象、給付項次共同決定。每個範圍獨立變動，空值代表共用。coverage_amounts 依金額類別分列，例如保額、日額、每次限額、自負額。沒有固定金額的豁免保障可只存條件及憑據

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1407"}
  @I1407 @term @version
  Scenario: I1407 核賠實際引用什麼
    Given 核賠實際引用什麼
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then run_clauses 和 run_coverage_terms 固定條款及條件集合。歷史核定沿理算鍵回查這兩表。批改後新增理算，不回填已決定的理算

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1292"}
  @L1292 @policy
  Scenario: L1292 哪張保單
    Given 哪張保單
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then policies.policy_id 是固定 UUID 主鍵。policy_no 為文字唯一鍵，保留前導零。此設計假設單一發號範圍。多家保險人可能重號時，應於匯入前分區或改用保險人加保單號碼的複合唯一鍵。lock_version 只控制並行更新

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1293"}
  @L1293 @policy @term
  Scenario: L1293 誰在當時擔任契約角色
    Given 誰在當時擔任契約角色
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then policy_roles 依保單、主體、角色挑選基準日以前且截止時已知的最新生效點，同日取最後登錄，再判斷 is_active。變更要保人時同交易解除舊角色並登錄新角色

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1294"}
  @L1294 @policy
  Scenario: L1294 投保哪一項
    Given 投保哪一項
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then coverage_no 在保單內唯一。同一商品可投保多次，每次建立獨立 coverage_id。coverage_effectivity 處理生效、停效、復效及終止，coverage_relations 維護主附約與批單關係

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1295"}
  @L1295 @term @policy
  Scenario: L1295 哪一版條文
    Given 哪一版條文
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then clauses 管理條款識別，clause_versions 指向不可變條文原件。先登錄該版給付種類，再由 coverage_clauses 記錄個別承保項目採用的期間及批改證明。已引用的版本不得補掛給付。商品發行新版不自動變更舊契約

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1296"}
  @L1296 @policy @item
  Scenario: L1296 哪個項目可給付
    Given 哪個項目可給付
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then coverage_benefits 指定給付項次、主給付條款及種類。核給時必須由當期同一條款版本的 clause_benefits 支持該種類。benefit_rules 依商品與條款給付定義規則，v_coverage_rules 將規則候選對應到契約項次。benefit_criteria 依規則版本選取判準，條款修訂時另建對應規則。其他附加或限制條款一併固定，條款服務判讀適用性與優先順序

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1297"}
  @L1297 @term @award
  Scenario: L1297 哪筆約定金額
    Given 哪筆約定金額
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then coverage_terms 的範圍由承保項目及選填的條款、承保對象、給付項次共同決定。每個範圍獨立變動，空值代表共用。coverage_amounts 依金額類別分列，例如保額、日額、每次限額、自負額。沒有固定金額的豁免保障可只存條件及憑據

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1298"}
  @L1298 @term @version
  Scenario: L1298 核賠實際引用什麼
    Given 核賠實際引用什麼
    When 依要回答的問題逐項審查並核對資料來源與規則
    Then run_clauses 和 run_coverage_terms 固定條款及條件集合。歷史核定沿理算鍵回查這兩表。批改後新增理算，不回填已決定的理算

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L281"}
  @I281 @recipient
  Scenario: I281 請款前的理賠查詢依 entitlement.v_recipient_benefits 依 payee_id 和 is_curren
    Given 請款前的理賠查詢依 entitlement.v_recipient_benefits 依 payee_id 和 is_current 篩選
    When 在該角色授權內反查
    Then 每位受領人可查各項給付、原受益人、核定本息、已付、預占和剩餘額。舊版另依受領鍵追查

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L282"}
  @I282 @request @recipient
  Scenario: I282 請款後的理賠查詢依 payment.v_payee_benefits 依 payee_id 篩選
    Given 請款後的理賠查詢依 payment.v_payee_benefits 依 payee_id 篩選
    When 在該角色授權內反查
    Then 本人、代領及聯名受款人的受益人、給付項目、款項性質、金額、最新狀態與來源分配鍵。聯名列不可跨人加總

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L283"}
  @I283 @request
  Scenario: I283 整合服務依 payment.v_request_export 依 request_id 讀整單
    Given 整合服務依 payment.v_request_export 依 request_id 讀整單
    When 在該角色授權內反查
    Then 每個 request_line_id 一列。每單只取一次表頭金額。受款代碼由受款主檔核發，聯名時指向已驗證的整組收款安排

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L284"}
  @I284 @finance
  Scenario: I284 財務人員依 財務本地 finance.v_payee_purposes 依 payee_ref 篩選
    Given 財務人員依 財務本地 finance.v_payee_purposes 依 payee_ref 篩選
    When 在該角色授權內反查
    Then 直接取得給付代碼、款項性質、幣別及逐行金額。給付名稱由雙方共用代碼表解讀，不需連回理賠

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L281"}
  @L281 @recipient
  Scenario: L281 請款前的理賠查詢依 entitlement.v_recipient_benefits 依 payee_id 和 is_curren
    Given 請款前的理賠查詢依 entitlement.v_recipient_benefits 依 payee_id 和 is_current 篩選
    When 在該角色授權內反查
    Then 每位受領人可查各項給付、原受益人、核定本息、已付、預占和剩餘額。舊版另依受領鍵追查

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L282"}
  @L282 @request @recipient
  Scenario: L282 請款後的理賠查詢依 payment.v_payee_benefits 依 payee_id 篩選
    Given 請款後的理賠查詢依 payment.v_payee_benefits 依 payee_id 篩選
    When 在該角色授權內反查
    Then 本人、代領及聯名受款人的受益人、給付項目、款項性質、金額、最新狀態與來源分配鍵。聯名列不可跨人加總

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L283"}
  @L283 @request
  Scenario: L283 整合服務依 payment.v_request_export 依 request_id 讀整單
    Given 整合服務依 payment.v_request_export 依 request_id 讀整單
    When 在該角色授權內反查
    Then 每個 request_line_id 一列。每單只取一次表頭金額。受款代碼由受款主檔核發，聯名時指向已驗證的整組收款安排

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L284"}
  @L284 @finance
  Scenario: L284 財務人員依 財務本地 finance.v_payee_purposes 依 payee_ref 篩選
    Given 財務人員依 財務本地 finance.v_payee_purposes 依 payee_ref 篩選
    When 在該角色授權內反查
    Then 直接取得給付代碼、款項性質、幣別及逐行金額。給付名稱由雙方共用代碼表解讀，不需連回理賠

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1303"}
  @I1303 @calc @decision
  Scenario: I1303 依條款應給多少
    Given 依條款應給多少
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 理算保留算式及採用版本。核賠決定每個項次的累計本金。已知總額即可封存，待查受益人不阻塞核賠。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1304"}
  @I1304 @split
  Scenario: I1304 誰有權領取
    Given 誰有權領取
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 分配決定以 claim_decision_id 引用核賠。分配及下游的 allocation_decision_id 指分配鍵，跨層必須經 claim_decision_id。每次引用至少一份證據，再寫完整候選結論、逐期權利、差額與封存。首次拒賠可無分配，原已給付後改拒賠須清理舊帳。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1305"}
  @I1305 @ratio @split
  Scenario: I1305 如何改分
    Given 如何改分
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 沿用同一審理單元的上一分配鍵。v_allocation_delta 比較兩次分配所依核定額，純重分為零。逐人及逐義務核對增減。已付溢款另走追收。結案後先行政重開，核賠金額改變才重走本金理算與核賠流程。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1306"}
  @I1306 @recipient
  Scenario: I1306 誰能實際收款
    Given 誰能實際收款
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 核定受領明細，以收款人主體鍵反查每筆給付與未請款本息。換人只核定剩餘款項，原受益權不變。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1307"}
  @I1307 @settle @pay
  Scenario: I1307 現在可付多少
    Given 現在可付多少
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 抵銷及結算在無在途預占時保存本金、利息兩個餘額快照。同一交易先寫全部明細，再以主檔核准，最後才可發指令。付款須符合最新分配、結算及餘額。部分付款後餘額改變須重新結算。全數抵銷不發零元指令。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1308"}
  @I1308 @pay
  Scenario: I1308 實際付了多少
    Given 實際付了多少
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 付款可合併多筆結算行，同一分配可分次付款。失敗釋放預占，銀行退匯再沖正實付。重新匯款保留原權利及歷次指令，另用新指令鍵。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1194"}
  @L1194 @calc @decision
  Scenario: L1194 依條款應給多少
    Given 依條款應給多少
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 理算保留算式及採用版本。核賠決定每個項次的累計本金。已知總額即可封存，待查受益人不阻塞核賠。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1195"}
  @L1195 @split
  Scenario: L1195 誰有權領取
    Given 誰有權領取
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 分配決定以 claim_decision_id 引用核賠。分配及下游的 allocation_decision_id 指分配鍵，跨層必須經 claim_decision_id。每次引用至少一份證據，再寫完整候選結論、逐期權利、差額與封存。首次拒賠可無分配，原已給付後改拒賠須清理舊帳。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1196"}
  @L1196 @ratio @split
  Scenario: L1196 如何改分
    Given 如何改分
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 沿用同一審理單元的上一分配鍵。v_allocation_delta 比較兩次分配所依核定額，純重分為零。逐人及逐義務核對增減。已付溢款另走追收。結案後先行政重開，核賠金額改變才重走本金理算與核賠流程。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1197"}
  @L1197 @recipient
  Scenario: L1197 誰能實際收款
    Given 誰能實際收款
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 核定受領明細，以收款人主體鍵反查每筆給付與未請款本息。換人只核定剩餘款項，原受益權不變。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1198"}
  @L1198 @settle @pay
  Scenario: L1198 現在可付多少
    Given 現在可付多少
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 抵銷及結算在無在途預占時保存本金、利息兩個餘額快照。同一交易先寫全部明細，再以主檔核准，最後才可發指令。付款須符合最新分配、結算及餘額。部分付款後餘額改變須重新結算。全數抵銷不發零元指令。

  # {"scope": "L", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/life_claims_simple_v0_1_8.md#L1199"}
  @L1199 @pay
  Scenario: L1199 實際付了多少
    Given 實際付了多少
    When 依要回答的問題逐項審查並核對資料與交易邊界
    Then 付款可合併多筆結算行，同一分配可分次付款。失敗釋放預占，銀行退匯再沖正實付。重新匯款保留原權利及歷次指令，另用新指令鍵。

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1820"}
  @I1820 @death
  Scenario: I1820 第一次收到公會通報
    Given 第一次收到公會通報
    When 採用 E1 公會通報
    Then 查證結果 REPORTED，一列引用

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1821"}
  @I1821 @death
  Scenario: I1821 同一人完成複核
    Given 同一人完成複核
    When 採用 E1 公會通報、E2 醫院診斷書、E3 死亡證明書
    Then 另建一次查證，新增三列引用。E1 沿用原鍵

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1822"}
  @I1822 @diagnosis
  Scenario: I1822 同一份診斷書也支持確診
    Given 同一份診斷書也支持確診
    When 採用 E2 醫院診斷書
    Then 由 diagnosis_evidence 連到實際確診，不再登錄一次 E2

  # {"scope": "I", "source": "https://github.com/Xing00000/claims-convergence-core/blob/fadc3a10b8d1152f0c42754acfadea5eb0f4e6da/insurance_claims_v0_1_8.md#L1823"}
  @I1823 @death @version
  Scenario: I1823 補發修正版
    Given 補發修正版
    When 採用 E4 為 E3 的新版
    Then 同一來源與外部紀錄鍵，使用新版本鍵。新查證引用 E4，舊查證仍指 E3

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L120-L121", "kind": "daily", "args": "1300 1000 366 365", "out": "365000"}
  @B001 @exp @med @limit
  Scenario: B001 病房膳食每日合格費 1300，日限額 1000，366 日
    Given 病房膳食每日合格費 1300，日限額 1000，366 日
    When 套用單次事故日數上限
    Then 僅採 365 日，365000

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L122-L123", "kind": "daily", "args": "2000 3000 91 90", "out": "180000"}
  @B002 @exp @med @limit
  Scenario: B002 加護病房實付每日 2000，日限額 3000，共 91 日
    Given 加護病房實付每日 2000，日限額 3000，共 91 日
    When 計算此項
    Then 90 日共 180000

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L124-L125", "kind": "daily", "args": "4000 3000 92 90", "out": "270000"}
  @B003 @exp @med @limit
  Scenario: B003 燒燙傷中心每日 4000，日限額 3000，共 92 日
    Given 燒燙傷中心每日 4000，日限額 3000，共 92 日
    When 另算燒燙傷項
    Then 270000，上限 90 日

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L144-L147", "kind": "quota", "args": "1 1", "out": "0"}
  @B004 @exp @med @surgery
  Scenario: B004 同一眼已付一次義眼費
    Given 同一眼已付一次義眼費
    When 再次申請同一眼
    Then 同一眼不重給，須區分側別

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L144-L147", "kind": "quota", "args": "0 1", "out": "1"}
  @B005 @exp @med @surgery
  Scenario: B005 左足曾付義肢，右足未付
    Given 左足曾付義肢，右足未付
    When 右足首次申請
    Then 右足仍有一次額度

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L152", "kind": "best", "args": "5000 58 82", "out": "4100"}
  @B006 @surgery @calc
  Scenario: B006 同場同位置多器官，手術基數 5000，比例 58%、82%
    Given 同場同位置多器官，手術基數 5000，比例 58%、82%
    When 選最高項
    Then 4100

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L153-L154", "kind": "pct", "args": "3000 60", "out": "1800"}
  @B007 @prior @source
  Scenario: B007 確認病房膳食給付基礎 3000
    Given 確認病房膳食給付基礎 3000
    When 計算出院在家療養金
    Then 1800

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L155-L156", "kind": "pct", "args": "4100 30", "out": "1230"}
  @B008 @prior @source
  Scenario: B008 已確認手術基礎 4100
    Given 已確認手術基礎 4100
    When 核算手術出院療養
    Then 1230

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L155-L156", "kind": "pct", "args": "2900 30", "out": "870"}
  @B009 @prior @version @source
  Scenario: B009 更正手術基礎為 2900
    Given 更正手術基礎為 2900
    When 重算療養金
    Then 870，保存原版

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L157-L159", "kind": "net", "args": "1000 300", "out": "700"}
  @B010 @exp @other
  Scenario: B010 已由健保支付 300，自付 700
    Given 已由健保支付 300，自付 700
    When 由總費用 1000 扣除不予給付部分
    Then 剩 700 待審

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L166-L173", "kind": "double", "args": "130 30", "out": "3900"}
  @B011 @stay @elect
  Scenario: B011 選日額 130，住院 30 天
    Given 選日額 130，住院 30 天
    When 計算日額
    Then 3900，排除同次實支

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L166-L173", "kind": "double", "args": "130 31", "out": "4160"}
  @B012 @stay @elect
  Scenario: B012 選日額 130，住院 31 天
    Given 選日額 130，住院 31 天
    When 超過三十天部分加倍
    Then 4160

  # {"scope": "IL", "source": "R06", "kind": "pct", "args": "4160 120", "out": "4992"}
  @B013 @stay @version
  Scenario: B013 日額原核 4160，符合增值
    Given 日額原核 4160，符合增值
    When 增加 20%
    Then 4992

  # {"scope": "IL", "source": "R06", "kind": "pct", "args": "4160 100", "out": "4160"}
  @B014 @stay @impact
  Scenario: B014 事後查明不符增值
    Given 事後查明不符增值
    When 改回原額
    Then 4160

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L93-L118", "kind": "coord", "args": "2800 1000 1600 3000", "out": "1200"}
  @B015 @exp @ded @other
  Scenario: B015 合格房費 2800、自負 1000、他保 1600、限額 3000
    Given 合格房費 2800、自負 1000、他保 1600、限額 3000
    When 適用取大扣除
    Then 1200

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L93-L118", "kind": "coord", "args": "2800 1000 0 3000", "out": "1800"}
  @B016 @exp @ded @other
  Scenario: B016 同例他保不適用
    Given 同例他保不適用
    When 扣除自負額
    Then 1800

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L119-L147", "kind": "coord", "args": "28 10 15 30", "out": "13"}
  @B017 @exp @ded @other
  Scenario: B017 合格支出 28 萬、免賠 10 萬、他保 15 萬、上限 30 萬
    Given 合格支出 28 萬、免賠 10 萬、他保 15 萬、上限 30 萬
    When 計算住院及手術給付，單位萬
    Then 13 萬

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L184", "kind": "duplicate", "args": "1 20000 15000", "out": "0"}
  @B018 @source @surgery
  Scenario: B018 當日門診手術已被指定住院款次涵蓋
    Given 當日門診手術已被指定住院款次涵蓋
    When 禁止重複認列
    Then 給付 0

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L184", "kind": "duplicate", "args": "0 20000 15000", "out": "5000"}
  @B019 @source @surgery
  Scenario: B019 同額住院給付只涵蓋另一日
    Given 同額住院給付只涵蓋另一日
    When 計算當日手術 20000 扣 15000
    Then 給付 5000

  # {"scope": "IL", "source": "R13", "kind": "quota", "args": "5 6", "out": "1"}
  @B020 @surgery @limit
  Scenario: B020 年度已採五次
    Given 年度已採五次
    When 審第六次
    Then 剩餘一次

  # {"scope": "IL", "source": "R13", "kind": "quota", "args": "6 6", "out": "0"}
  @B021 @surgery @limit
  Scenario: B021 年度已採六次
    Given 年度已採六次
    When 審第七次
    Then 剩餘零次

  # {"scope": "IL", "source": "R12", "kind": "merge", "args": "14 14 1", "out": "1"}
  @B022 @stay @period
  Scenario: B022 同病同院，間隔十四天
    Given 同病同院，間隔十四天
    When 全鑫合併
    Then 合併

  # {"scope": "IL", "source": "R12", "kind": "merge", "args": "15 14 1", "out": "0"}
  @B023 @stay @period
  Scenario: B023 同病同院，間隔十五天
    Given 同病同院，間隔十五天
    When 全鑫合併
    Then 分開

  # {"scope": "IL", "source": "R12", "kind": "merge", "args": "10 14 0", "out": "0"}
  @B024 @stay @period
  Scenario: B024 同病換院，第十天
    Given 同病換院，第十天
    When 全鑫要求同院
    Then 分開

  # {"scope": "IL", "source": "R12", "kind": "merge", "args": "10 90 1", "out": "1"}
  @B025 @stay @period
  Scenario: B025 同病換院，第十天
    Given 同病換院，第十天
    When 綜合住院按九十日規則
    Then 合併

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L205-L212", "kind": "pct", "args": "100 5", "out": "5"}
  @B026 @assess @metric
  Scenario: B026 第二年保額 100 萬首次輕度失智
    Given 第二年保額 100 萬首次輕度失智
    When 按 5% 核定
    Then 5 萬

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L213-L222", "kind": "pct", "args": "100 100", "out": "100"}
  @B027 @assess @due
  Scenario: B027 滿九十日仍生存，第二年繳費中
    Given 滿九十日仍生存，第二年繳費中
    When 按 100% 核定
    Then 100 萬

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L213-L222", "kind": "pct", "args": "100 105", "out": "105"}
  @B028 @assess @due
  Scenario: B028 同一案改為繳費期滿
    Given 同一案改為繳費期滿
    When 按 105% 核定
    Then 105 萬

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L233-L238", "kind": "shares", "args": "100 20 60 40", "out": "48 32"}
  @B029 @share @scope
  Scenario: B029 喪葬限額 100，先順位 20，同順位保額 60 與 40
    Given 喪葬限額 100，先順位 20，同順位保額 60 與 40
    When 分攤餘額
    Then 48 與 32

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L239-L241"}
  @B030 @due @term @pay
  Scenario: B030 契約有效且保險年齡滿 99 歲仍生存
    Given 契約有效且保險年齡滿 99 歲仍生存
    When 給付當年度保額
    Then 實際給付後終止契約

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L242-L244"}
  @B031 @prior @assess
  Scenario: B031 已給付中重度失智
    Given 已給付中重度失智
    When 受理另一終局給付
    Then 不可再給，保留先前輕度紀錄

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L199-L204"}
  @B032 @death @recover @version
  Scenario: B032 已依失蹤約定給付，後來生還
    Given 已依失蹤約定給付，後來生還
    When 重審死亡基礎
    Then 保留原給付與追還，另審存續期其他請求

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L253-L260"}
  @B033 @doc @metric @id
  Scenario: B033 輕度失智評量表由要保人本人開具
    Given 輕度失智評量表由要保人本人開具
    When 審查證明資格
    Then 要求合格證明，不能自證

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L38-L40"}
  @B034 @incident @death @liab
  Scenario: B034 承保期間發生意外致死
    Given 承保期間發生意外致死
    When 核對團員與事故
    Then 按死亡保額及請求權核付

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L43-L46", "kind": "dis", "args": "70 40 40", "out": "40"}
  @B035 @dis @assess
  Scenario: B035 合併失能 70，前失能 40，單獨 40
    Given 合併失能 70，前失能 40，單獨 40
    When 計算較高保障
    Then 40，無須虛構歷史給付

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L43-L46", "kind": "dis", "args": "80 30 40", "out": "50"}
  @B036 @dis @assess
  Scenario: B036 合併失能 80，前失能 30，單獨 40
    Given 合併失能 80，前失能 30，單獨 40
    When 計算較高保障
    Then 50

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L47-L48", "kind": "net", "args": "100 0", "out": "100"}
  @B037 @death @received
  Scenario: B037 死亡金 100，失能核准 30 尚未受領
    Given 死亡金 100，失能核准 30 尚未受領
    When 按已受領額扣減
    Then 100

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L47-L48", "kind": "net", "args": "100 10", "out": "90"}
  @B038 @death @received
  Scenario: B038 死亡金 100，失能已受領 10
    Given 死亡金 100，失能已受領 10
    When 扣已領金額
    Then 90

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L47-L48", "kind": "net", "args": "100 10 20", "out": "70"}
  @B039 @death @received
  Scenario: B039 死亡金 100，失能兩次受領 10、20
    Given 死亡金 100，失能兩次受領 10、20
    When 扣實領合計
    Then 70

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L49-L50", "kind": "cap", "args": "30000 35000", "out": "30000"}
  @B040 @med @exp @limit
  Scenario: B040 意外治療合理必要費 35000，每次上限 30000
    Given 意外治療合理必要費 35000，每次上限 30000
    When 按同次傷害彙總
    Then 30000

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L53-L55", "kind": "within", "args": "23 24", "out": "1"}
  @B041 @exp @incident @doc
  Scenario: B041 護照意外遺失，23 小時後向警方報案
    Given 護照意外遺失，23 小時後向警方報案
    When 查驗報案時間
    Then 符合報案期限，續審必要重置費

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L53-L55", "kind": "within", "args": "25 24", "out": "0"}
  @B042 @exp @incident @doc
  Scenario: B042 護照遺失，25 小時後才報案
    Given 護照遺失，25 小時後才報案
    When 查驗報案時間
    Then 不符期限

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L53-L55"}
  @B043 @exp @incident
  Scenario: B043 遺失信用卡，已及時報案
    Given 遺失信用卡，已及時報案
    When 審旅行文件費
    Then 排除信用卡，不以報案取代資格

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L57-L62", "kind": "cap", "args": "100000 120000", "out": "100000"}
  @B044 @exp @limit @proof
  Scenario: B044 跨境家屬善後必要費 120000，單位為每團員
    Given 跨境家屬善後必要費 120000，單位為每團員
    When 核對家屬費用上限
    Then 100000

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L57-L62", "kind": "cap", "args": "50000 60000", "out": "50000"}
  @B045 @exp @limit
  Scenario: B045 境內家屬必要費 60000
    Given 境內家屬必要費 60000
    When 套每團員上限
    Then 50000

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L63-L66", "kind": "cap", "args": "50000 30000 30000", "out": "50000"}
  @B046 @exp @limit @proof
  Scenario: B046 同一境內事故業者協助兩家屬分別支出 30000
    Given 同一境內事故業者協助兩家屬分別支出 30000
    When 按每事故上限
    Then 共 50000

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L63-L66", "kind": "cap", "args": "100000 130000", "out": "100000"}
  @B047 @exp @limit
  Scenario: B047 跨境業者必要費合計 130000
    Given 跨境業者必要費合計 130000
    When 按事故上限
    Then 共 100000

  # {"scope": "IL", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L63-L66"}
  @B048 @exp @proof @id
  Scenario: B048 業者提交同業開立的單據正本
    Given 業者提交同業開立的單據正本
    When 核對開立人
    Then 拒作有效正本

  # {"scope": "I", "source": "R04", "kind": "advance", "args": "100 30 1", "out": "70 30"}
  @B049 @liab @split
  Scenario: B049 責任上限 100，業者先賠 30，可扣
    Given 責任上限 100，業者先賠 30，可扣
    When 分別計算雙方權利
    Then 70 與 30

  # {"scope": "I", "source": "R04", "kind": "advance", "args": "100 30 0", "out": "100 0"}
  @B050 @liab @split
  Scenario: B050 責任上限 100，業者先賠 30，另約不得扣
    Given 責任上限 100，業者先賠 30，另約不得扣
    When 按例外處理
    Then 100 與 0

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E5%9F%BA%E6%9C%AC%E6%A2%9D%E6%AC%BE.txt#L223-L225"}
  @B051 @loss @obj
  Scenario: B051 成套動產僅一件受損
    Given 成套動產僅一件受損
    When 評估使用重要性與價值
    Then 不得直接判定整套全損

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E5%9F%BA%E6%9C%AC%E6%A2%9D%E6%AC%BE.txt#L226-L231", "kind": "under", "args": "200 60 20", "out": "100"}
  @B052 @loss @ded
  Scenario: B052 損失 200，保額價值比六成，自負 20
    Given 損失 200，保額價值比六成，自負 20
    When 先乘後扣
    Then 100，不能反序得 108

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E5%9F%BA%E6%9C%AC%E6%A2%9D%E6%AC%BE.txt#L257-L263", "kind": "reinstate", "args": "100 40 80 40", "out": "80"}
  @B053 @restore @loss
  Scenario: B053 保額 100，先賠 40，次損 80，事前已復額 40
    Given 保額 100，先賠 40，次損 80，事前已復額 40
    When 核對餘額
    Then 80

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E5%9F%BA%E6%9C%AC%E6%A2%9D%E6%AC%BE.txt#L257-L263", "kind": "reinstate", "args": "100 40 80 0", "out": "60"}
  @B054 @restore @loss
  Scenario: B054 次損發生後才復額
    Given 次損發生後才復額
    When 按事故當時餘額
    Then 60

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E5%9F%BA%E6%9C%AC%E6%A2%9D%E6%AC%BE.txt#L292-L297", "kind": "net", "args": "90 25", "out": "65"}
  @B055 @loss @recover
  Scenario: B055 損失 90，第三人已賠 25
    Given 損失 90，第三人已賠 25
    When 扣除既賠
    Then 剩 65，重複已付則追還

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%9C%B0%E9%9C%87%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L8-L16", "kind": "quake", "args": "60 40 80 10 71", "out": "70"}
  @B056 @loss @ded @period
  Scenario: B056 相隔 71 小時損失 60、40，比例八成，自負 10
    Given 相隔 71 小時損失 60、40，比例八成，自負 10
    When 按一次事故計算
    Then 70

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%9C%B0%E9%9C%87%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L8-L16", "kind": "quake", "args": "60 40 80 10 73", "out": "60"}
  @B057 @loss @ded @period
  Scenario: B057 相隔 73 小時，同樣金額
    Given 相隔 73 小時，同樣金額
    When 分案扣自負
    Then 60

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%9C%B0%E9%9C%87%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L17-L20"}
  @B058 @incident @loss
  Scenario: B058 地震引發海潮高漲
    Given 地震引發海潮高漲
    When 審本附加條款
    Then 依列舉除外排除

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E6%8A%B5%E6%8A%BC%E6%AC%8A%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L4-L9", "kind": "priority", "args": "800 500", "out": "500 300"}
  @B059 @mort @split
  Scenario: B059 核定 800，未清債務 500
    Given 核定 800，未清債務 500
    When 優先清償
    Then 抵押權人 500、被保險人 300

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E6%8A%B5%E6%8A%BC%E6%AC%8A%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L10-L13"}
  @B060 @mort @doc
  Scenario: B060 抵押權人代理申請但未附餘額證明
    Given 抵押權人代理申請但未附餘額證明
    When 查驗代理文件
    Then 要求補證

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E6%8A%B5%E6%8A%BC%E6%AC%8A%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L17-L19", "kind": "within", "args": "14 15", "out": "1"}
  @B061 @mort @doc
  Scenario: B061 欠費，通知後第 14 天代繳
    Given 欠費，通知後第 14 天代繳
    When 判斷例外
    Then 符合代繳期限

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%95%86%E6%A5%AD%E7%81%AB%E7%81%BD%E4%BF%9D%E9%9A%AA%E6%8A%B5%E6%8A%BC%E6%AC%8A%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L17-L19", "kind": "within", "args": "16 15", "out": "0"}
  @B062 @mort @doc
  Scenario: B062 欠費，通知後第 16 天才代繳
    Given 欠費，通知後第 16 天才代繳
    When 判斷例外
    Then 不符合代繳期限

  # {"scope": "I", "source": "https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E7%A7%9F%E9%87%91%E6%90%8D%E5%A4%B1%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE%28%E5%95%86%E6%A5%AD%E9%81%A9%E7%94%A8%29.txt#L28-L43", "kind": "rent", "args": "85 30 20 100", "out": "100"}
  @B063 @loss @limit @exp
  Scenario: B063 已核租損 85，復原費 30，減損 20，限額 100
    Given 已核租損 85，復原費 30，減損 20，限額 100
    When 先限費再限總額
    Then 100

  # {"scope": "I", "source": "P10", "kind": "threshold", "args": "920000 75 689999", "out": "0"}
  @B064 @obj @loss
  Scenario: B064 折後車價 920000，可修費 689999
    Given 折後車價 920000，可修費 689999
    When 檢查 75% 門檻
    Then 未達

  # {"scope": "I", "source": "P10", "kind": "threshold", "args": "920000 75 690000", "out": "1"}
  @B065 @obj @loss @elect
  Scenario: B065 折後車價 920000，可修費 690000
    Given 折後車價 920000，可修費 690000
    When 檢查 75% 門檻
    Then 達門檻，續查方案

  # {"scope": "IL", "source": "BR-82", "kind": "over", "args": "30000 20000 15000", "out": "5000"}
  @B066 @exp @limit
  Scenario: B066 喪葬費同池 30000，已核 20000
    Given 喪葬費同池 30000，已核 20000
    When 再請 15000
    Then 超限 5000

  # {"scope": "IL", "source": "BR-82", "kind": "over", "args": "8000 5000 3000", "out": "0"}
  @B067 @exp @med
  Scenario: B067 單據一行 8000
    Given 單據一行 8000
    When 分給兩次住院 5000、3000
    Then 總額吻合

  # {"scope": "IL", "source": "BR-82", "kind": "over", "args": "3000 3001", "out": "1"}
  @B068 @exp @med
  Scenario: B068 第二段可領 3000
    Given 第二段可領 3000
    When 認列 3001
    Then 超出 1

  # {"scope": "I", "source": "BR-82", "kind": "sum", "args": "15000 50000", "out": "65000"}
  @B069 @exp @repair @loss
  Scenario: B069 車體修繕工資與零件共 65000
    Given 車體修繕工資與零件共 65000
    When 停用醫療後按同一損失分別連結 15000 與 50000
    Then 分攤合計 65000，無須虛構住院

  # {"scope": "I", "source": "BR-82"}
  @B070 @exp @repair @obj
  Scenario: B070 一張發票兩行，分別屬兩車不同損失
    Given 一張發票兩行，分別屬兩車不同損失
    When 第一輛車的審理單元取第二輛車的損失
    Then 核對各自受損物和損失，拒絕錯接

  # {"scope": "I", "source": "BR-82"}
  @B071 @legal @liab @exp @reserve
  Scenario: B071 責任險抗辯律師費及第三人和解金同案
    Given 責任險抗辯律師費及第三人和解金同案
    When 將理賠處理費和對外損害分列
    Then 保留責任、費用資格及限額是否共用的依據

  # {"scope": "IL", "source": "BR-82"}
  @B072 @exp @proof
  Scenario: B072 同一承修商同號發票影像重送，來源鍵不同
    Given 同一承修商同號發票影像重送，來源鍵不同
    When 試圖建立第二個內部憑證鍵
    Then 開立者及正規原件鍵相同時拒絕另建

  # {"scope": "IL", "source": "BR-82", "kind": "over", "args": "7500 8000", "out": "500"}
  @B073 @exp @version
  Scenario: B073 原列 8000，既有分攤 8000
    Given 原列 8000，既有分攤 8000
    When 原件更正為 7500
    Then 原分攤超額 500 時拒絕，先追加取代才可更正

  # {"scope": "IL", "source": "BR-82", "kind": "multiply", "args": "100 32", "out": "3200"}
  @B074 @fx @exp @med
  Scenario: B074 外幣醫療單據 USD 100，案件 TWD，匯率 32
    Given 外幣醫療單據 USD 100，案件 TWD，匯率 32
    When 直接以 TWD 認列
    Then 匯率證據完整時換算 3200，缺證據拒絕

  # {"scope": "I", "source": "BR-82", "kind": "multiply", "args": "50 32", "out": "1600"}
  @B075 @fx @repair @exp
  Scenario: B075 外幣拖吊 USD 50，案件 TWD，匯率 32
    Given 外幣拖吊 USD 50，案件 TWD，匯率 32
    When 不經醫療模組直接認列
    Then 非醫療外幣拖吊可認列 1600，原幣控額 50

  # {"scope": "IL", "source": "BR-81", "kind": "sum", "args": "600000 1200000 3000 6000", "out": "1809000"}
  @B076 @recipient @request @finance @interest
  Scenario: B076 同一受領人身故與意外本金 600000、1200000，利息 3000、6000
    Given 同一受領人身故與意外本金 600000、1200000，利息 3000、6000
    When 一單四行送財務
    Then 合計 1809000，依原鍵回查

  # {"scope": "IL", "source": "BR-81", "kind": "net", "args": "400000 150000", "out": "250000"}
  @B077 @recipient @pay
  Scenario: B077 甲受領權 400000，已付 150000
    Given 甲受領權 400000，已付 150000
    When 將未付款改派乙
    Then 250000 可改派

  # {"scope": "IL", "source": "BR-81", "kind": "over", "args": "400000 410000", "out": "10000"}
  @B078 @recipient @pay
  Scenario: B078 受益人 600000，代理人只獲授權 400000
    Given 受益人 600000，代理人只獲授權 400000
    When 代理請領 410000
    Then 超權 10000

  # {"scope": "IL", "source": "BR-81", "kind": "sum", "args": "400000 -150000 10000", "out": "260000"}
  @B079 @recipient @refund
  Scenario: B079 受領 400000，已付 150000，其中退匯 10000
    Given 受領 400000，已付 150000，其中退匯 10000
    When 依原單重核
    Then 260000 可供重核

  # {"scope": "IL", "source": "BR-81"}
  @B080 @recipient @pay
  Scenario: B080 現有受領人授權立即撤銷，無替代人，未付 100000
    Given 現有受領人授權立即撤銷，無替代人，未付 100000
    When 嘗試建立零位受領人的撤銷版
    Then 允許空停領版本，拒絕原代理新請款，未付 100000 保留

  # {"scope": "IL", "source": "BR-71", "kind": "shares", "args": "1000000 0 3 2", "out": "600000 400000"}
  @B081 @ratio @split
  Scenario: B081 申請分配 1000000，第一順位 3 比 2
    Given 申請分配 1000000，第一順位 3 比 2
    When 逐人計算
    Then 600000 和 400000

  # {"scope": "IL", "source": "BR-71", "kind": "equal", "args": "100 3", "out": "34 33 33"}
  @B082 @ratio @split
  Scenario: B082 同順位三人均分 100 元，精度 0
    Given 同順位三人均分 100 元，精度 0
    When 依 UUID 升序派尾差
    Then 34、33、33

  # {"scope": "IL", "source": "BR-75", "kind": "multiply", "args": "100 5", "out": "500"}
  @B083 @award @calc
  Scenario: B083 保額 100 萬、約定 5 倍
    Given 保額 100 萬、約定 5 倍
    When 申請 500 萬
    Then 不因超過一倍直接拒絕

  # {"scope": "IL", "source": "BR-75", "kind": "over", "args": "100 500", "out": "400"}
  @B084 @award @calc
  Scenario: B084 保額 100 萬、約定 1 倍
    Given 保額 100 萬、約定 1 倍
    When 誤核 500 萬
    Then 超額 400 萬

  # {"scope": "IL", "source": "BR-76"}
  @B085 @death @incident
  Scenario: B085 死亡已查證，只採 EXCLUDED
    Given 死亡已查證，只採 EXCLUDED
    When 核給意外身故
    Then 缺有效近因，拒絕

  # {"scope": "IL", "source": "BR-76"}
  @B086 @death @version
  Scenario: B086 死亡查證已撤銷
    Given 死亡查證已撤銷
    When 直接核給一般身故
    Then 拒絕引用撤銷版

  # {"scope": "IL", "source": "BR-78", "kind": "family", "args": "50 35 30 10 20", "out": "15"}
  @B087 @family @limit
  Scenario: B087 家庭限額 50 萬，單人限額 30 萬，家庭已用 35 萬，本人已用 10 萬
    Given 家庭限額 50 萬，單人限額 30 萬，家庭已用 35 萬，本人已用 10 萬
    When 本人再申請 20 萬
    Then 可用 15 萬

  # {"scope": "IL", "source": "BR-78", "kind": "net", "args": "750000 500000 100000 80000", "out": "70000"}
  @B088 @hold @limit
  Scenario: B088 限額 750000，已付 500000，核未付 100000，保留 80000
    Given 限額 750000，已付 500000，核未付 100000，保留 80000
    When 計算可用額
    Then 70000

  # {"scope": "IL", "source": "BR-78", "kind": "net", "args": "750000 680000 0", "out": "70000"}
  @B089 @hold @limit
  Scenario: B089 同一保留 80000 已轉正式占用
    Given 同一保留 80000 已轉正式占用
    When 重新計算
    Then 仍為 70000

  # {"scope": "IL", "source": "R07", "kind": "net", "args": "750000 730000 10000", "out": "10000"}
  @B090 @hold @limit
  Scenario: B090 年度 750000，已付 730000，未申請應付一萬
    Given 年度 750000，已付 730000，未申請應付一萬
    When 核算可用
    Then 10000

  # {"scope": "IL", "source": "I1460", "kind": "net", "args": "100 10", "out": "90"}
  @B091 @diagnosis @assess @decision
  Scenario: B091 同一罹癌日同一項次由 10 萬改判 100 萬
    Given 同一罹癌日同一項次由 10 萬改判 100 萬
    When 算淨增額
    Then 補 90 萬

  # {"scope": "IL", "source": "I1460", "kind": "sum", "args": "100 10", "out": "110"}
  @B092 @diagnosis @item @decision
  Scenario: B092 重度與初期屬不同獨立項目
    Given 重度與初期屬不同獨立項目
    When 依條款分別核 100 萬和 10 萬
    Then 累計 110 萬

  # {"scope": "IL", "source": "I1460", "kind": "net", "args": "100 10", "out": "90"}
  @B093 @prior @source
  Scenario: B093 不同項目，重度須扣初期
    Given 不同項目，重度須扣初期
    When 引用舊決定扣 10 萬
    Then 重度淨額 90 萬

  # {"scope": "IL", "source": "I1460", "kind": "sum", "args": "10 0", "out": "10"}
  @B094 @prior @elect
  Scenario: B094 不同項目，先給付 10 萬後互斥
    Given 不同項目，先給付 10 萬後互斥
    When 重度項目不得給付
    Then 累計仍 10 萬

  # {"scope": "IL", "source": "I1493", "kind": "interest", "args": "100000 10 10 365", "out": "273.9726"}
  @B095 @interest @doc
  Scenario: B095 A 本金 100000 年率 10%
    Given A 本金 100000 年率 10%
    When 計 10 天，年基數 365
    Then 利息 273.9726

  # {"scope": "IL", "source": "I1493", "kind": "interest", "args": "60000 10 2 365", "out": "32.8767"}
  @B096 @interest @pay
  Scenario: B096 A 部分支付後本金 60000 年率 10%
    Given A 部分支付後本金 60000 年率 10%
    When 計 2 天
    Then 32.8767

  # {"scope": "IL", "source": "I1493", "kind": "interest", "args": "60000 10 0 365", "out": "0"}
  @B097 @interest
  Scenario: B097 停計 2 天
    Given 停計 2 天
    When 計有效天數 0
    Then 0

  # {"scope": "IL", "source": "I1493", "kind": "interest", "args": "60000 10 3 365", "out": "49.3151"}
  @B098 @interest
  Scenario: B098 復計 3 天
    Given 復計 3 天
    When 按剩餘本金計
    Then 49.3151

  # {"scope": "IL", "source": "I1493", "kind": "interest", "args": "200000 5 4 365", "out": "109.5890"}
  @B099 @interest @doc
  Scenario: B099 C 同案另一附約 200000 年率 5%
    Given C 同案另一附約 200000 年率 5%
    When 計 4 天
    Then 109.5890

  # {"scope": "IL", "source": "I1722", "kind": "sum", "args": "20000 6000 30000 -3000 -5000", "out": "48000"}
  @B100 @calc @limit @ded
  Scenario: B100 住院、加護、手術三項核算後
    Given 住院、加護、手術三項核算後
    When 扣自負及超限
    Then 48000

  # {"scope": "IL", "source": "V11", "kind": "net", "args": "60 15 5", "out": "40"}
  @B101 @refund @pay
  Scenario: B101 付款 60 先後退 15、5
    Given 付款 60 先後退 15、5
    When 按原明細核對淨實付
    Then 40

  # {"scope": "I", "source": "P09", "kind": "net", "args": "6 5", "out": "1"}
  @B102 @loss @calc
  Scenario: B102 營業中斷，等待五工作日
    Given 營業中斷，等待五工作日
    When 第六工作日，週末排除
    Then 計一工作日

  # {"scope": "IL", "source": "擴充假設", "kind": "threshold", "args": "4 100 4", "out": "1"}
  @B103 @incident @decision @calc
  Scenario: B103 旅遊不便，航班延誤滿四小時定額 3000
    Given 旅遊不便，航班延誤滿四小時定額 3000
    When 實際延誤四小時，無支出
    Then 按假設條款給付 3000，不要求收據

  # {"scope": "IL", "source": "擴充假設", "kind": "cap", "args": "5000 3200 2400", "out": "5000"}
  @B104 @exp @limit
  Scenario: B104 行李延誤實支限額 5000
    Given 行李延誤實支限額 5000
    When 必要用品單據 3200 與 2400
    Then 核上限 5000

  # {"scope": "I", "source": "擴充假設", "kind": "net", "args": "200000 30000 10000", "out": "160000"}
  @B105 @obj @loss @ded
  Scenario: B105 海運貨損 200000，殘值 30000，自負 10000
    Given 海運貨損 200000，殘值 30000，自負 10000
    When 依假定條款扣除
    Then 160000

  # {"scope": "I", "source": "擴充假設", "kind": "cap", "args": "20000 30000", "out": "20000"}
  @B106 @loss @repair @exp
  Scenario: B106 工程險施工機具受損及清運費另限 20000
    Given 工程險施工機具受損及清運費另限 20000
    When 清運實支 30000
    Then 此費用核 20000，保留本體損失

  # {"scope": "IL", "source": "擴充假設", "kind": "below", "args": "49 50 50000", "out": "50000"}
  @B107 @incident @calc
  Scenario: B107 農業指數險低於雨量門檻定額 50000
    Given 農業指數險低於雨量門檻定額 50000
    When 指數 49，門檻 50
    Then 按約定指數，無須修繕發票

  # {"scope": "I", "source": "擴充假設", "kind": "cap", "args": "100 80 80", "out": "100"}
  @B108 @exp @loss @limit
  Scenario: B108 網路險同一事件有復原費和營業中斷
    Given 網路險同一事件有復原費和營業中斷
    When 兩項各 80，共用額度 100
    Then 總計不超過 100，個別額不任意拆分

  # {"scope": "I", "source": "擴充假設", "kind": "pct", "args": "50000 60", "out": "30000"}
  @B109 @liab @dis @inst
  Scenario: B109 僱主責任險薪資補償 60%，月薪 50000
    Given 僱主責任險薪資補償 60%，月薪 50000
    When 核付一整月
    Then 30000

  # {"scope": "I", "source": "擴充假設", "kind": "credit", "args": "100000 20000 80", "out": "64000"}
  @B110 @loss @calc @recover
  Scenario: B110 信用保險應收 100000，已收回 20000，承保 80%
    Given 信用保險應收 100000，已收回 20000，承保 80%
    When 先扣收回額再乘比例
    Then 64000

  # {"scope": "I", "source": "擴充假設"}
  @B111 @legal @incident @liab
  Scenario: B111 索賠基礎責任險，事故早於追溯日
    Given 索賠基礎責任險，事故早於追溯日
    When 保期內首次提出要求
    Then 先檢查追溯條件，不能僅依索賠日核給

  # {"scope": "IL", "source": "擴充假設", "kind": "net", "args": "10 7", "out": "3"}
  @B112 @inst @transfer @death
  Scenario: B112 失能年金保證十期，第七期身故，前七期已付
    Given 失能年金保證十期，第七期身故，前七期已付
    When 按假設條款轉付剩餘保證期
    Then 三期，後續非保證期另查生存

  # {"scope": "IL", "source": "擴充假設", "kind": "higher", "args": "1000000 800000", "out": "1000000"}
  @B113 @fund @death @calc
  Scenario: B113 投資型身故保證 1000000，帳戶價值 800000
    Given 投資型身故保證 1000000，帳戶價值 800000
    When 約定取高
    Then 1000000

  # {"scope": "IL", "source": "擴充假設"}
  @B114 @diagnosis @dis @decision
  Scenario: B114 未達失能門檻但符合重大傷病
    Given 未達失能門檻但符合重大傷病
    When 獨立審理兩給付
    Then 保留一准一拒，原疾病事實不改

  # {"scope": "IL", "source": "擴充假設"}
  @B115 @diagnosis @impact @version
  Scenario: B115 同一診斷資料被更正，原核准及原拒賠各一件
    Given 同一診斷資料被更正，原核准及原拒賠各一件
    When 查受影響清單
    Then 兩件均列入，不以付款紀錄篩選

  # {"scope": "IL", "source": "擴充假設"}
  @B116 @group @term @impact
  Scenario: B116 航空意外團體給付，名冊補登
    Given 航空意外團體給付，名冊補登
    When 更正事故當日有效資格
    Then 保留原決定並觸發重審

  # {"scope": "I", "source": "擴充假設", "kind": "cap", "args": "60 80", "out": "60"}
  @B117 @loss @recover
  Scenario: B117 保證保險履約違約，損失 80 保證額 60
    Given 保證保險履約違約，損失 80 保證額 60
    When 按假定上限核算
    Then 60，追償另行處理

  # {"scope": "I", "source": "I44、I1869"}
  @B118 @exp @repair @loss
  Scenario: B118 公司倉庫受損，承修商先估價後開立實付發票
    Given 公司倉庫受損，承修商先估價後開立實付發票
    When 按責任險損失串接兩份文件
    Then 估價作查證，實付進費用行，舊例不得排除非醫療費用

  # {"scope": "I", "source": "I13、I14194"}
  @B119 @exp @obj
  Scenario: B119 公司是事故受損方，法人開立拖吊發票
    Given 公司是事故受損方，法人開立拖吊發票
    When 驗證開立者與費用所屬事故當事人
    Then 費用開立者可為法人，獨立核對受損方

  # {"scope": "I", "source": "I23328、I23356"}
  @B120 @exp @loss @repair
  Scenario: B120 同一審理單元含申請甲乙，分別對應損失甲乙
    Given 同一審理單元含申請甲乙，分別對應損失甲乙
    When 把甲專屬費用分攤到乙專屬損失
    Then 若條款要求逐項歸屬應拒絕錯接
