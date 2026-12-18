# 理賠規則定義 v0.1.6｜從條款到資料列的反驗

**結論　現有 11 張表能表示巢狀分支與固定項目查表。新增商品只改資料的目標，遇到日期差、比例計算及逐筆集合判斷就會受限。** 最需要先修正的是範例執行器未讀取來源給付限制。若資料提供者沒有代為處理，條款改了仍可能給出一樣的結果。

以 [PR #31 合併版規則定義](https://github.com/Xing00000/claims-convergence-core/blob/6b80eae4944a432897b370c5d32efc539e4d1563/claims_rule_definitions.md) 為固定基線。檢查六份 Arcpoise 正規化文本，含三份富邦人壽商品條款、旅行業責任保險參考條款及兩份商火附加條款。款次連結固定到原始語料提交。數值為條款片段的假設案情，未核對個別簽發保單或原始 PDF。

## 1　先改一列，確認它有沒有真的參與決策

[全鑫第 8 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L137-L147)及[第 9 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L171-L183)要求辨別當日手術有沒有依指定款次給付。用原例計劃 1、費用 20,000、年度已有五次、無他保。固定一筆同日、來源 INPATIENT、款次 8.3.9 的手術付款。

|測試|原例解譯器|讀取來源條件的對照轉接器|
|---|---|---|
|兩款都允許，來源為 8.3.9|外部傳入當日則為 0|0|
|移除 8.3.9，僅留 8.3.8，原始事實不變|若仍收到同日則為 0|5,000|
|刪除全部來源定義|仍接受傳入的日期集合|報缺少來源定義|
|有完整查詢且查無付款|5,000|5,000|
|未取得付款清單且需判定重複給付|報缺值|報缺值|

移除款次是**測試模型是否會跟著資料變動**，並非主張條款應刪掉該款。原始程式只讀 PAID_PROCEDURE_DAYS。SQL 雖存有 benefit_inputs，運算函數沒有引用它。對照轉接器在同案、已付款手術已確認的前提下，從資料列讀給付、款次，做配對後才投影日期。它仍不負責判定哪些費用算作手術，亦未解決跨事故、已撤回或部分受領。

另有兩個邊界。原解譯器載入無決策表的純公式會出現 KeyError。以下模型測試先把零列關係初始化為空集合。未變更原始檔案。以未知計劃 PX 加上已滿六次測試，原例直接傳回 COUNT_LIMIT，並未驗證計劃，若商品要求先驗計劃，須在最外層或輸入驗證階段處理。

## 2　實際生成六份規則資料，共 198 列

各模型單獨載入，保留原例的兩個輸出名稱。PAYABLE 在查表、互斥及日期測試中只充當觀察結果的入口，其值未必為金額。未建立商品綁定或虛構保單。每份 SQL 先解析，再以資料列驅動測試。

|模型與條款|列數|判斷與實測|邊界|
|---|---:|---|---|
|DISABILITY [旅行業責任第 5 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L44-L46)|19|合併額扣先前失能後與單獨額取大，兩例為 40、50|既有運算可算。給定三筆附表額，未解決同手足多失能分組。|
|RENT [租金損失第 7 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E7%A7%9F%E9%87%91%E6%90%8D%E5%A4%B1%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE%28%E5%95%86%E6%A5%AD%E9%81%A9%E7%94%A8%29.txt#L37-L43)|31|必要費用 30、減損 20、限額 100。租損 85、60 時得到 100、80|既有 SUB 可模擬加法。依賴負中間值，建議提供 ADD。|
|PAIR [全鑫同次同部位](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L181-L183)|35|同次同部位、同次不同部位、不同次同部位，分別傳回 1、2、2|巢狀 FIRST 可表達單一配對，2 僅表示這條限制沒有排除第二項。不能推論兩者都應賠。|
|RATE [綜合住院附表二](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L306-L308)|27|以兩筆手術代碼進 UNIQUE，取回 58%、82%|現有決策列足以查小型表。代碼為示意，只取兩列。|
|SURGERY [綜合住院第 12 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L148-L158)、[附表一](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E7%B6%9C%E5%90%88%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L282-L290)|51|原例找不到 MUL。僅在記憶體補上乘法後，療養金為 870、1,230、600|單一手術，假設依算得的手術給付作基礎，未觸及住院總限額。若應以實際支付為準，須另取支付事實。|
|READMIT [全鑫第 11 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E5%85%A8%E9%91%AB%E4%B8%80%E5%B9%B4%E6%9C%9F%E4%BD%8F%E9%99%A2%E9%86%AB%E7%99%82%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA%E9%99%84%E7%B4%84_%E6%A2%9D%E6%AC%BE.txt#L216-L219)|35|原例找不到 DAYS。補入日期差後，同院間隔 14、15 天分別合併、不合併，換院 10 天不合併|已確認同病、日期順序及效期。尚未驗多段住院的傳遞及契約屆滿例外。|

前四份模型共 9 組輸入使用原運算集。後兩份共 6 組使用測試語言 PROBE-2，只在記憶體加入兩個通用函數。原 CORE-1 的 operator_code 可存任意非空代碼，寫得進資料庫不代表引擎認得。原始全鑫 12 例另行重跑。這些測試不代表完整商品通過。

## 3　真正需要補資料模型的反例

|條款|從明細推得的結果|現行限制|
|---|---|---|
|[旅行業責任第 5 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-accident-liability/normalized/%E6%97%85%E8%A1%8C%E6%A5%AD%E8%B2%AC%E4%BB%BB%E4%BF%9D%E9%9A%AA%E5%8F%83%E8%80%83%E6%A2%9D%E6%AC%BE.txt#L47-L47)|死亡額 100。同日只領 10，餘 90。同日分領 10、20，餘 70。|兩組 DATE_SET 完全相同。投影至日期後，任何下游運算都無法分辨。要保留分項識別、受領人、金額與日期。|
|[憶心相守第 16 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/%E5%AF%8C%E9%82%A6%E4%BA%BA%E5%A3%BD%E6%86%B6%E5%BF%83%E7%9B%B8%E5%AE%88%E7%B5%82%E8%BA%AB%E5%81%A5%E5%BA%B7%E4%BF%9D%E9%9A%AA_%E6%A2%9D%E6%AC%BE.txt#L229-L238)|假設適用喪葬上限，先順位已占 20、餘 80。A 保額 60，晚到同順位 B 保額 40，A 從 60 改為 48。|要對多契約依要保時間分組，扣除先順位，再按同組保額分攤。單一 PRIOR_TOTAL 或 SHARE 會把判斷移給提供者。|
|[商火地震附加條款第 2 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/%E5%9C%B0%E9%9C%87%E4%BF%9D%E9%9A%AA%E9%99%84%E5%8A%A0%E6%A2%9D%E6%AC%BE.txt#L8-L16)|損失 60、40，比例 80%，自負額 10。相隔 71 小時合計 70，73 小時合計 60。|DATE 不足以判斷小時，還需時間戳、事故分組、組內加總與逐組扣減。三次以上的視窗錨點須先取得條款解釋。|

以上三項為獨立手算及資料粒度反例，未冒充解譯器成功執行。固定已知筆數可展開成多個輸入，但無法讓一份規則處理任意筆數。原本的 ELIGIBLE_COST、PRIOR_ANNUAL_COUNT 和 OTHER_ORIGINAL_RECEIPT_PAID 也應逐一拆解，界定費用分類、年度邊界與收據正本等條件由誰定義。

## 4　下一輪修正順序

1. **先修載入及來源映射。** 索引、引數及規則列一律限定 model_id。原例索引只按節點名稱，不能混載兩版。實際套用 benefit_inputs，區分缺設定、查無與未知。發布前驗證所有分支的型別、循環、引數數量及支援的運算子。這些先沿用既有表。
2. **擴充版本化語言。** 增加 ADD、MUL、DIV、日期差、時間差、曆月運算及明確取整。金額運算要驗幣別、零分母與捨入位置。新增函數要升語言版，不覆寫 CORE-1。
3. **新增具型別的集合及欄位引用。** 每個集合宣告一筆資料的識別與可讀欄位，讓規則能在一列內同時比較人、日期、部位、金額。沿用 operations、arguments 表達 FILTER、SUM、COUNT_DISTINCT、GROUP_BY 與分組後計算。先證明同日兩筆受領不會被消掉，再驗跨事故及晚到更正。
4. **保留既有決策表。** 小型查表與巢狀條件已可表達。大量附表的獨立版本、共用子模型、批註優先順位及組合衝突尚待專項驗證。本次未完成外部產品功能對標。

## 5　重現方式

將本檔與上述固定版 claims_rule_definitions.md 放在同一目錄。以下 Python 程式先驗 Git blob 再載入該檔內的範例程式，使用 pglast 8.9。未啟動資料庫。下方另附完整模型資料列供對照。

```python
from pathlib import Path
from hashlib import sha1
from collections import defaultdict
from datetime import date,timedelta
from decimal import Decimal
from pglast import parse_sql
from uuid import uuid5,NAMESPACE_URL
import re
p=Path('claims_rule_definitions.md')
raw=p.read_bytes()
assert sha1(b'blob %d\0'%len(raw)+raw).hexdigest()=='9ad755686f619db27d5c12bc2edc3f3b8a45bc6e'
doc=raw.decode()
fence=chr(96)*3
source=doc.split(fence+'python\n')[1].split(fence)[0]
# 原始執行器及原始十二例
exec(source,{})
ns={}
exec(source.split('for delta,expected')[0],ns)
base=ns['base']
before=ns['calc'](base)
origin=ns['data']['benefit_inputs']
ns['data']['benefit_inputs']=[]
assert ns['calc'](base)==before
assert ns['calc'](base|{'PAID_PROCEDURE_DAYS':{base['PROCEDURE_DAY']}})[0]==0
print('removed source filters: still returns 0 for supplied date')
assert ns['calc'](base|{'PLAN_CODE':'PX','PRIOR_ANNUAL_COUNT':6})[1]=='COUNT_LIMIT'
# 對照版轉接器，只處理已限定同案與已付款的手術資料
def project(filters,paid):
    wanted={(b,p) for m,n,b,p in filters if n=='days'}
    if not wanted or paid is None: raise ValueError('incomplete')
    days={d for b,p,d in paid if (b,p) in wanted}
    return ns['calc'](base|{'PAID_PROCEDURE_DAYS':days})[0]
line=('INPATIENT','8.3.9',base['PROCEDURE_DAY'])
assert project(origin,[line])==0
assert project(origin[:1],[line])==5000
assert project(origin,[('INPATIENT','8.3.7',line[2])])==5000
assert project(origin,[])==5000
for defs,items in [([], [line]),(origin,None)]:
    try:project(defs,items)
    except ValueError:pass
    else:raise AssertionError('missing reference')
loader=source[source.index('data={}'):source.index('day=date(')]
def build(name,fields,literals,operations,decisions,out,version='CORE-1'):
    m=str(uuid5(NAMESPACE_URL,'urn:claims:example:'+name))
    db=defaultdict(list)
    def put(t,*a):db[t].append((m,*a))
    put('model_versions',name,'1',version)
    for n,typ in fields.items():put('input_nodes',n,n.upper(),typ)
    for n,(typ,x) in literals.items():put('constants',n,typ,str(x))
    put('constants','label','CODE',name)
    for n,(op,*args) in operations.items():
        put('operations',n,op)
        for i,k in enumerate(args,1):put('arguments',n,i,k)
    for n,(policy,*rows) in decisions.items():
        put('decision_tables',n,policy)
        for i,(c,v) in enumerate(rows,1):put('decision_rows',n,i*10,c,v)
    for key in ('input_nodes','constants','operations','decision_tables'):
        for row in db[key]:put('nodes',row[1])
    put('outputs','PAYABLE',out)
    put('outputs','ROUTING_REASON','label')
    nodes=[r[1] for r in db['nodes']]
    assert len(set(nodes))==len(nodes)
    assert all(x in nodes for r in db['arguments'] for x in [r[1],r[3]])
    assert all(x in nodes for r in db['decision_rows'] for x in r[3:])
    def literal(v):return str(v) if type(v)==int else "'"+v.replace("'","''")+"'"
    order='model_versions nodes input_nodes constants operations arguments decision_tables decision_rows outputs'
    text='\n'.join('insert into rules.'+t+' values\n'+',\n'.join(
        '('+', '.join(map(literal,r))+')' for r in db[t])+';' for t in order.split() if db[t])
    parse_sql(text)
    # 檢視實際 SQL 可在此使用 print(text)
    return text,sum(map(len,db.values()))
def run(dml,extra=False):
    # 每次只載一份模型，保留原本的求值與分支行為
    env={'sql':['',dml]}
    code=loader.replace("data={}","data={k:[] for k in ('operations','arguments','decision_tables','decision_rows','constants','input_nodes')}")
    if extra:
        code=code.replace("'SUB':sub", "'MUL':lambda a,b:a*b,'DAYS':lambda a,b:(a-b).days,'SUB':sub")
    exec(source[:source.index('doc=Path')]+code,env)
    return env['calc']
M,N,C,D,B='MONEY','NUMBER','CODE','DATE','BOOLEAN'
def probe(name,definition,cases,missing=None):
    dml,count=build(name,*definition)
    original=run(dml)
    fn=run(dml,True) if missing else original
    if missing:
        try:original(cases[0][0])
        except KeyError as e:assert e.args[0]==missing
        else:raise AssertionError(name)
    answers=[]
    for ctx,expected in cases:
        result=fn(ctx)[0]
        assert result==expected,(name,ctx,result,expected)
        answers.append(str(result))
    print(name,count,missing or 'CORE-1',answers)
    return dml
# 先前失能與合併失能的查表金額作輸入
probe('DISABILITY',({'combined':M,'old':M,'alone':M},{},
 {'net':('SUB','combined','old'),'pay':('MAX','net','alone')},{},'pay'),
 [({'COMBINED':70,'OLD':40,'ALONE':40},40),({'COMBINED':80,'OLD':30,'ALONE':40},50)])
# 加法可化為兩次減法，但正式模型宜有 ADD
probe('RENT',({'rent':M,'expense':M,'saved':M,'limit':M},{'zero':(M,0)},
 {'allow':('MIN','expense','saved'),'negative':('SUB','zero','allow'),
  'both':('SUB','rent','negative'),'pay':('MIN','limit','both')},{},'pay'),
 [({'RENT':85,'EXPENSE':30,'SAVED':20,'LIMIT':100},100),
  ({'RENT':60,'EXPENSE':30,'SAVED':20,'LIMIT':100},80)])
# 一對處置的場次與部位，1 表示只可給付一項，2 表示此限制未命中
probe('PAIR',({'session_a':C,'session_b':C,'site_a':C,'site_b':C},
 {'one':(N,1),'two':(N,2),'yes':(B,'true')},
 {'session':('EQ','session_a','session_b'),'same':('EQ','site_a','site_b')},
 {'site_rule':('FIRST',('same','one'),('yes','two')),
  'pair':('FIRST',('session','site_rule'),('yes','two'))},'pair'),
 [({'SESSION_A':'A','SESSION_B':s,'SITE_A':'X','SITE_B':x},k)
  for s,x,k in [('A','X',1),('A','Y',2),('B','X',2)]])
# 固定表列查值。測試標量時 PAYABLE 暫作測試輸出埠
fields={'surgery':C}
literals={'a':(C,'APPENDIX'),'b':(C,'GALLBLADDER'),'r1':(N,'0.58'),'r2':(N,'0.82')}
ops={'ca':('EQ','surgery','a'),'cb':('EQ','surgery','b')}
dec={'rate':('UNIQUE',('ca','r1'),('cb','r2'))}
probe('RATE',(fields,literals,ops,dec,'rate'),
 [({'SURGERY':'APPENDIX'},Decimal('0.58')),({'SURGERY':'GALLBLADDER'},Decimal('0.82'))])
probe('SURGERY',(fields|{'cost':M},literals|{'cap':(M,5000),'factor':(N,'0.30'),'top':(M,1500)},
 ops|{'limit':('MUL','cap','rate'),'base':('MIN','cost','limit'),
 'amount':('MUL','base','factor'),'pay':('MIN','top','amount')},dec,'pay','PROBE-2'),
 [({'SURGERY':s,'COST':c},k) for s,c,k in [('APPENDIX',5000,870),('GALLBLADDER',5000,1230),
  ('GALLBLADDER',2000,600)]],'MUL')
# 同疾病且保障有效，日期順序及醫院識別已核實
d=date(2024,2,20)
probe('READMIT',({'start':D,'end':D,'hospital_a':C,'hospital_b':C},
 {'bound':(N,14),'no':(B,'false'),'yes':(B,'true')},
 {'gap':('DAYS','start','end'),'within':('GE','bound','gap'),'same':('EQ','hospital_a','hospital_b')},
 {'merge':('FIRST',('same','within'),('yes','no'))},'merge','PROBE-2'),
 [({'START':d+timedelta(days=k),'END':d,'HOSPITAL_A':'A','HOSPITAL_B':h},x)
  for k,h,x in [(14,'A',True),(15,'A',False),(10,'B',False)]],'DAYS')
# 同一範圍內多筆失能受領都在同一天，兩組 DATE_SET 相同
day=date(2026,1,3)
a,b=[(day,10)],[(day,10),(day,20)]
assert {d for d,x in a}=={d for d,x in b}
assert [100-sum(x for d,x in rows) for rows in (a,b)]==[90,70]
# 同順位比例分攤，新增一筆未付款契約
assert [min(60,80*60//sum(group)) for group in ([60],[60,40])]==[60,48]
# 兩次地震，先依事故分組，再按比例、扣除自負額
assert [sum(max(0,x*8//10-10) for x in ([100] if gap<72 else [60,40]))
        for gap in (71,73)]==[70,60]

```

<details>
<summary>DISABILITY 模型資料列</summary>

```sql
insert into rules.model_versions values
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'DISABILITY', '1', 'CORE-1');
insert into rules.nodes values
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'combined'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'old'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'alone'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'label'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'net'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'pay');
insert into rules.input_nodes values
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'combined', 'COMBINED', 'MONEY'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'old', 'OLD', 'MONEY'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'alone', 'ALONE', 'MONEY');
insert into rules.constants values
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'label', 'CODE', 'DISABILITY');
insert into rules.operations values
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'net', 'SUB'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'pay', 'MAX');
insert into rules.arguments values
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'net', 1, 'combined'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'net', 2, 'old'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'pay', 1, 'net'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'pay', 2, 'alone');
insert into rules.outputs values
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'PAYABLE', 'pay'),
('ad96c0d5-27e5-524f-9df8-97ae0454e60c', 'ROUTING_REASON', 'label');
```

</details>

<details>
<summary>RENT 模型資料列</summary>

```sql
insert into rules.model_versions values
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'RENT', '1', 'CORE-1');
insert into rules.nodes values
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'rent'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'expense'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'saved'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'limit'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'zero'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'label'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'allow'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'negative'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'both'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'pay');
insert into rules.input_nodes values
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'rent', 'RENT', 'MONEY'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'expense', 'EXPENSE', 'MONEY'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'saved', 'SAVED', 'MONEY'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'limit', 'LIMIT', 'MONEY');
insert into rules.constants values
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'zero', 'MONEY', '0'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'label', 'CODE', 'RENT');
insert into rules.operations values
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'allow', 'MIN'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'negative', 'SUB'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'both', 'SUB'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'pay', 'MIN');
insert into rules.arguments values
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'allow', 1, 'expense'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'allow', 2, 'saved'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'negative', 1, 'zero'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'negative', 2, 'allow'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'both', 1, 'rent'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'both', 2, 'negative'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'pay', 1, 'limit'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'pay', 2, 'both');
insert into rules.outputs values
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'PAYABLE', 'pay'),
('de7482eb-315f-5afe-93b4-4180bdd7a746', 'ROUTING_REASON', 'label');
```

</details>

<details>
<summary>PAIR 模型資料列</summary>

```sql
insert into rules.model_versions values
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'PAIR', '1', 'CORE-1');
insert into rules.nodes values
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'session_a'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'session_b'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'site_a'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'site_b'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'one'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'two'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'yes'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'label'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'session'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'same'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'site_rule'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'pair');
insert into rules.input_nodes values
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'session_a', 'SESSION_A', 'CODE'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'session_b', 'SESSION_B', 'CODE'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'site_a', 'SITE_A', 'CODE'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'site_b', 'SITE_B', 'CODE');
insert into rules.constants values
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'one', 'NUMBER', '1'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'two', 'NUMBER', '2'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'yes', 'BOOLEAN', 'true'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'label', 'CODE', 'PAIR');
insert into rules.operations values
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'session', 'EQ'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'same', 'EQ');
insert into rules.arguments values
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'session', 1, 'session_a'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'session', 2, 'session_b'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'same', 1, 'site_a'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'same', 2, 'site_b');
insert into rules.decision_tables values
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'site_rule', 'FIRST'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'pair', 'FIRST');
insert into rules.decision_rows values
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'site_rule', 10, 'same', 'one'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'site_rule', 20, 'yes', 'two'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'pair', 10, 'session', 'site_rule'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'pair', 20, 'yes', 'two');
insert into rules.outputs values
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'PAYABLE', 'pair'),
('2f0e449f-4ca5-5d75-a5d0-3d125fdc3619', 'ROUTING_REASON', 'label');
```

</details>

<details>
<summary>RATE 模型資料列</summary>

```sql
insert into rules.model_versions values
('dd366922-9400-581c-8cf8-3501014a8826', 'RATE', '1', 'CORE-1');
insert into rules.nodes values
('dd366922-9400-581c-8cf8-3501014a8826', 'surgery'),
('dd366922-9400-581c-8cf8-3501014a8826', 'a'),
('dd366922-9400-581c-8cf8-3501014a8826', 'b'),
('dd366922-9400-581c-8cf8-3501014a8826', 'r1'),
('dd366922-9400-581c-8cf8-3501014a8826', 'r2'),
('dd366922-9400-581c-8cf8-3501014a8826', 'label'),
('dd366922-9400-581c-8cf8-3501014a8826', 'ca'),
('dd366922-9400-581c-8cf8-3501014a8826', 'cb'),
('dd366922-9400-581c-8cf8-3501014a8826', 'rate');
insert into rules.input_nodes values
('dd366922-9400-581c-8cf8-3501014a8826', 'surgery', 'SURGERY', 'CODE');
insert into rules.constants values
('dd366922-9400-581c-8cf8-3501014a8826', 'a', 'CODE', 'APPENDIX'),
('dd366922-9400-581c-8cf8-3501014a8826', 'b', 'CODE', 'GALLBLADDER'),
('dd366922-9400-581c-8cf8-3501014a8826', 'r1', 'NUMBER', '0.58'),
('dd366922-9400-581c-8cf8-3501014a8826', 'r2', 'NUMBER', '0.82'),
('dd366922-9400-581c-8cf8-3501014a8826', 'label', 'CODE', 'RATE');
insert into rules.operations values
('dd366922-9400-581c-8cf8-3501014a8826', 'ca', 'EQ'),
('dd366922-9400-581c-8cf8-3501014a8826', 'cb', 'EQ');
insert into rules.arguments values
('dd366922-9400-581c-8cf8-3501014a8826', 'ca', 1, 'surgery'),
('dd366922-9400-581c-8cf8-3501014a8826', 'ca', 2, 'a'),
('dd366922-9400-581c-8cf8-3501014a8826', 'cb', 1, 'surgery'),
('dd366922-9400-581c-8cf8-3501014a8826', 'cb', 2, 'b');
insert into rules.decision_tables values
('dd366922-9400-581c-8cf8-3501014a8826', 'rate', 'UNIQUE');
insert into rules.decision_rows values
('dd366922-9400-581c-8cf8-3501014a8826', 'rate', 10, 'ca', 'r1'),
('dd366922-9400-581c-8cf8-3501014a8826', 'rate', 20, 'cb', 'r2');
insert into rules.outputs values
('dd366922-9400-581c-8cf8-3501014a8826', 'PAYABLE', 'rate'),
('dd366922-9400-581c-8cf8-3501014a8826', 'ROUTING_REASON', 'label');
```

</details>

<details>
<summary>SURGERY 模型資料列</summary>

```sql
insert into rules.model_versions values
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'SURGERY', '1', 'PROBE-2');
insert into rules.nodes values
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'surgery'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'cost'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'a'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'b'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'r1'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'r2'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'cap'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'factor'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'top'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'label'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'ca'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'cb'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'limit'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'base'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'amount'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'pay'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'rate');
insert into rules.input_nodes values
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'surgery', 'SURGERY', 'CODE'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'cost', 'COST', 'MONEY');
insert into rules.constants values
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'a', 'CODE', 'APPENDIX'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'b', 'CODE', 'GALLBLADDER'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'r1', 'NUMBER', '0.58'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'r2', 'NUMBER', '0.82'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'cap', 'MONEY', '5000'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'factor', 'NUMBER', '0.30'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'top', 'MONEY', '1500'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'label', 'CODE', 'SURGERY');
insert into rules.operations values
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'ca', 'EQ'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'cb', 'EQ'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'limit', 'MUL'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'base', 'MIN'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'amount', 'MUL'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'pay', 'MIN');
insert into rules.arguments values
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'ca', 1, 'surgery'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'ca', 2, 'a'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'cb', 1, 'surgery'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'cb', 2, 'b'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'limit', 1, 'cap'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'limit', 2, 'rate'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'base', 1, 'cost'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'base', 2, 'limit'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'amount', 1, 'base'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'amount', 2, 'factor'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'pay', 1, 'top'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'pay', 2, 'amount');
insert into rules.decision_tables values
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'rate', 'UNIQUE');
insert into rules.decision_rows values
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'rate', 10, 'ca', 'r1'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'rate', 20, 'cb', 'r2');
insert into rules.outputs values
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'PAYABLE', 'pay'),
('d09a9975-0a04-545b-a255-5794a88e7ccd', 'ROUTING_REASON', 'label');
```

</details>

<details>
<summary>READMIT 模型資料列</summary>

```sql
insert into rules.model_versions values
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'READMIT', '1', 'PROBE-2');
insert into rules.nodes values
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'start'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'end'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'hospital_a'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'hospital_b'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'bound'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'no'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'yes'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'label'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'gap'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'within'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'same'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'merge');
insert into rules.input_nodes values
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'start', 'START', 'DATE'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'end', 'END', 'DATE'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'hospital_a', 'HOSPITAL_A', 'CODE'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'hospital_b', 'HOSPITAL_B', 'CODE');
insert into rules.constants values
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'bound', 'NUMBER', '14'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'no', 'BOOLEAN', 'false'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'yes', 'BOOLEAN', 'true'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'label', 'CODE', 'READMIT');
insert into rules.operations values
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'gap', 'DAYS'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'within', 'GE'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'same', 'EQ');
insert into rules.arguments values
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'gap', 1, 'start'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'gap', 2, 'end'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'within', 1, 'bound'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'within', 2, 'gap'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'same', 1, 'hospital_a'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'same', 2, 'hospital_b');
insert into rules.decision_tables values
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'merge', 'FIRST');
insert into rules.decision_rows values
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'merge', 10, 'same', 'within'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'merge', 20, 'yes', 'no');
insert into rules.outputs values
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'PAYABLE', 'merge'),
('b8c6f6d8-c3ba-5ba3-860e-602294ec68ab', 'ROUTING_REASON', 'label');
```

</details>
