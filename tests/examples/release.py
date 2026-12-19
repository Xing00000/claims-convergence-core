def verify_release15():
    from itertools import product
    from math import isfinite
    def event(seq, t, prior, opening):
        return seq == len(prior)+1 and isfinite(t) and t >= max([opening]+prior)
    assert event(2,16,[16],9) and not event(2,15,[16],9)
    assert not event(1,10,[],11) and not event(1,float("inf"),[],11)
    def delta(old,new):
        def cash(x): return 0 if x=="DENIED" else x
        a,b = cash(old),cash(new)
        return None if a is None or b is None else b-a
    assert delta("DENIED",100)==100 and delta(100,"DENIED")==-100
    assert delta(None,100) is None and delta(100,None) is None
    balances=[due-(paid-ret) for due,paid,ret in [(42,60,20),(28,40,0)]]
    assert balances==[2,-12] and sum(balances)==70-(100-20)
    nodes=range(5)
    def links(group,star):
        return {(i,j) for i in group for j in group
                if i!=j and (not star or min(group) in (i,j))}
    def reach(seed,edges):
        found={seed}
        while True:
            more={j for i,j in edges if i in found}-found
            if not more: return found
            found.update(more)
    def walk(a,b,seed,star):
        return reach(seed,links(a,star)|links(b,star)|{(2,3)})
    assert walk({0,1},{1,2},0,True)=={0,1,2,3}
    assert walk({0,1},{1,2},3,True)=={3}
    groups=[{i for i in nodes if mask>>i&1} for mask in range(32)]
    for a,b,seed in product(groups,groups,nodes):
        assert walk(a,b,seed,True)==walk(a,b,seed,False)
    for mask in range(16):
        eligible={i for i in range(4) if mask>>i&1}
        ancestors={i-1 for i in eligible if i}
        for i in (3,2,1):
            if i in ancestors: ancestors.add(i-1)
        visible={i for i in eligible if not any(j>i for j in eligible)}
        assert eligible-ancestors==visible
verify_release15()
