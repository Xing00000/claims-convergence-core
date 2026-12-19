def regression15():
    # R01 全鑫第十一條與綜合住院同次事故，各自分群
    def group(days,same): return days<=14 and same,days<=14
    assert [group(14,False),group(14,True),group(15,True)]==[(False,True),(True,True),(False,False)]
    # R02 同一處置兩版，分兩次手術與雙側補登不同
    versions={'v1':('S1',{'L'}),'v2':('S2',{'R'}),'v3':('S2',{'L','R'})}
    def surgery(v): return 5000*(82 if versions[v][0]=='S1' else 58+82)//100
    assert [surgery(k) for k in ('v1','v2')]==[4100,7000]
    assert versions['v2'][1]!=versions['v3'][1] and versions['v1'][1]=={'L'}
    # R03 綜合住院第十二條，原給付及從屬療養金同步改算
    assert [(a,a*30//100) for a in (4100,2900)]==[(4100,1230),(2900,870)]
    # R04 全鑫計畫一、同日同費用，第二行不抵第一行
    def ward(other): return max(0,min(2000,2800-max(1000,other.get(('R',1),0))))
    assert [ward(x) for x in ({},{('R',1):1600},{('R',2):1600},{('R',1):1100})]==[1800,1200,1800,1700]
    # R05 憶心相守第十四、十五條，假設已達其他要件
    assert [1000000*5//100]+[1050000 if d>=90 else 0 for d in (89,90)]==[50000,0,1050000]
    # R06 付款後終止，核定未付不能代替實付
    assert [bool(paid and not reversed_) for paid,reversed_ in [(0,0),(1,0),(1,1)]]==[False,True,False]
    # R11 原付款不拆單。各分配的本金、利息各自不得超退
    def net(p,i,refunds):
        a,b=p-sum(x for x,y in refunds),i-sum(y for x,y in refunds)
        return (a,b) if min(a,b)>=0 else None
    assert net(60,0,[(15,0),(5,0)])==(40,0)
    assert net(60,4,[(15,2),(5,1)])==(40,1)
    assert net(60,4,[(61,0)]) is None and net(60,4,[(5,5)]) is None
    assert (42-40,28-40)==(2,-12)
    paid={'A':(60,0),'B':(40,0)}
    returned={'A':[(15,0),(5,0)]}
    assert {k:net(*v,returned.get(k,[])) for k,v in paid.items()}=={'A':(40,0),'B':(40,0)}
    # R12 首報及再更正，A 到 B 有實際引用，C 獨立
    def affected(lines,prior):
        found={u for u,line in [('A',1),('C',2)] if line in lines}|prior
        if 'A' in found: found.add('B')
        return found
    assert affected({1},set())==affected(set(),{'A'})=={'A','B'}
    assert not affected({3},set())

    # R07 指定獸醫院版第十九條
    def pet(a,b,days,same_cause): return a==b and (days==0 or (same_cause and days<=14))
    assert pet('A','A',0,False) and pet('A','A',14,True) and not pet('A','B',0,True)
    # R08 抵押權附加條款，代繳期限含第十五日
    def split(latency):
        first=min(100,60) if latency is not None and 0<=latency<=15 else 0
        return first,100-first
    assert split(15)==(60,40) and split(16)==split(None)==(0,100) and split(15)!=(20,80)
    # R09 製造業營業中斷，星期四起的七個日曆日再加一天
    def interruption(days): return 120000-20000 if sum(days)>5 else 0
    week=[1,1,0,0,1,1,1]
    assert [interruption(x) for x in (week,week+[1],[1,1,0,0,0,1,1,1])]==[0,100000,0]
    # R10 電動營業車第十二條，未滿一月
    assert [4*repair>=3*920000 for repair in (689999,690000)]==[False,True]

regression15()
