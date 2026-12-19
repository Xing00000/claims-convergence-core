from itertools import product
# 採認雙鍵或排除理由。前步或原始輸入。空白及外鍵另驗。
def group(a,e,r):
    return (a and e and not r) or (not a and not e and r)
def operand(p,c,i):
    return (p and not c and not i) or (not p and c and i)
states=set(product((False,True),repeat=3))
assert {v for v in states if group(*v)}=={(1,1,0),(0,0,1)}
assert {v for v in states if operand(*v)}=={(1,0,0),(0,1,1)}
def merge(left,right):
    if left.keys() & right.keys(): raise ValueError('重複鍵')
    return {**{k:(v,None) for k,v in left.items()},**{k:(None,v) for k,v in right.items()}}
def restore(rows):
    return ({k:a for k,(a,b) in rows.items() if a is not None},
            {k:b for k,(a,b) in rows.items() if b is not None})
pairs=[({'r1':('job1','member1')},{'r2':'expired'}),
       ({('r',2,1):1},{('r',2,2):('deductible',1)})]
for left,right in pairs:
    assert restore(merge(left,right))==(left,right)
    try: merge(left,{next(iter(left)):'conflict'})
    except ValueError: pass
    else: raise AssertionError('未擋下位置衝突')
def earlier(step,prior): return prior<step
assert earlier(2,1) and not earlier(2,2) and not earlier(2,3)
