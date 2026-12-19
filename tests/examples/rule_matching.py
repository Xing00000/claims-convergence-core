def rule_matches(policy, product, version, benefit, modifiers, source_policy):
    return ((product, version, benefit) == ('P','C1','B')
            and set(modifiers) == {'M1'} and source_policy == policy)

for p in ('A','B'):
    assert rule_matches(p,'P','C1','B',['M1'],p)
for bad in [('Q','C1','B',['M1'],'A'), ('P','C2','B',['M1'],'A'),
            ('P','C1','D',['M1'],'A'), ('P','C1','B',[],'A'),
            ('P','C1','B',['M1','M2'],'A'), ('P','C1','B',['M1'],'B')]:
    assert not rule_matches('A',*bad)
