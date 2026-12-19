def verify_changes():
    from itertools import product
    count = 0
    for paid,back,asof,amount in product(range(1,6),range(1,9),range(1,10),(1,99,1000)):
        if back < paid: continue
        ledger = [(paid,amount),(back,-amount)]
        net = sum(v for d,v in ledger if d<=asof)
        if net != (amount if paid<=asof<back else 0):
            raise ValueError((paid,back,asof,amount))
        count += 1
    for original,new,paid in product(range(0,101,10),repeat=3):
        if paid>original: continue
        diff = new-original
        outstanding = original-paid
        offset = min(outstanding,max(0,-diff))
        review = max(0,-diff-offset)
        due = outstanding-offset+max(0,diff)
        if (due,review)!=(max(new-paid,0),max(paid-new,0)):
            raise ValueError((original,new,paid))
        count += 1
    return count

assert verify_changes()==1536
