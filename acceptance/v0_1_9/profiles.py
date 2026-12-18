from pathlib import Path
from itertools import combinations
from uuid import UUID
from pglast import parser,parse_plpgsql
import re
def build_I(ddl, disabled=(), approved_rules=()):
    """回傳全新資料庫用 SQL 文字。無資料庫或網路操作。"""
    off=set(disabled)
    if not off: return ddl
    blocks=re.compile(r'^-- @module (\w+)\ncreate table (\w+)\.(\w+) \(\n([\s\S]*?)^\);\n',re.M)
    available={m[1] for m in blocks.finditer(ddl)}
    if off-available: raise ValueError('未知或本版沒有的模組')
    gone={m[3]:m[4] for m in blocks.finditer(ddl) if m[1] in off}
    for block in blocks.finditer(ddl):
        if block[3]=='encounter_objects' and 'loss' in off:
            gone[block[3]]=block[4]
    sql=blocks.sub(lambda m:'' if m[3] in gone else m[0],ddl)
    if 'loss' in off:
        sql=re.sub(r'(?m)^-- (?:6p|9p|10p|19p) .*\n','',sql)
        sql=re.sub(r'(?ms)^-- BEGIN LOSS18.*?^-- END LOSS18\n','',sql)
    if 'reserves' in off:
        sql=re.sub(r'(?ms)^-- BEGIN RES21.*?^-- END RES21\n','',sql)
        sql=re.sub(r'(?m)^-- 13b .*\n','',sql)
    if 'medical' in off:
        sql=re.sub(r'(?ms)^-- BEGIN MED22.*?^-- END MED22\n','',sql)
    if off & {'medical','loss'}:
        sql=re.sub(r'(?ms)^-- BEGIN OBJECT15.*?^-- END OBJECT15\n','',sql)
    def adapter(m):
        if m[1] not in gone: return m[0]
        fields=re.findall(r'^ +(\w+) +(uuid|text|integer|bigint|boolean|timestamptz|date|time|numeric\(\d+, *\d+\))(?= |,|\n|$)',gone[m[1]],re.M)
        if not fields: raise ValueError(m[1])
        return 'create view opt_api.'+m[1]+' with (security_invoker=true) as select '+', '.join(
            'null::'+ty+' as '+col for col,ty in fields)+' where false;'
    sql=re.sub(r'^create view opt_api\.(\w+) .*?;$',adapter,sql,flags=re.M)
    sql=re.sub(r'^create (?:unique index|index|constraint trigger|trigger) [^;]*? on (\w+)\b[^;]*;\n',
               lambda m:'' if m[1] in gone else m[0],sql,flags=re.M)
    sql=re.sub(r"^ \('(\w+)','O',[^\n]*\n",lambda m:'' if m[1] in gone else m[0],sql,flags=re.M)
    sql=sql.replace(",\n ) as manifest","\n ) as manifest")
    if set(gone).intersection(re.findall(r'\breferences (\w+)',sql)): raise ValueError('仍有外鍵引用停用表')
    rules=sorted({str(UUID(str(x))) for x in approved_rules})
    permitted='rule_version_id in ('+', '.join("'"+x+"'" for x in rules)+')' if rules else 'false'
    guards=['alter table adjudication.claim_calculations add constraint approved_profile check ('+permitted+');']
    if 'coordination' in off:
        guards.append("alter table product.benefit_coordination_rules add check (mode_code<>'EXCLUSIVE');")
    if 'finance' in off:
        guards+=["alter table entitlement.awarded_benefits add check (benefit_kind<>'WAIVER');",
                 "alter table settlement.settlement_adjustments add check (adjustment_code<>'OFFSET');",
                 "alter table settlement.settlement_authorizations add check (adjustment_code<>'OFFSET');"]
    return sql.rstrip().removesuffix('commit;')+'\n'+'\n'.join(guards)+'\ncommit;\n'

def build_L(ddl, disabled=(), approved_rules=()):
    """回傳全新資料庫用 SQL 文字。無資料庫或網路操作。"""
    off=set(disabled)
    if not off: return ddl
    blocks=re.compile(r'^-- @module (\w+)\ncreate table (\w+)\.(\w+) \(\n([\s\S]*?)^\);\n',re.M)
    available={m[1] for m in blocks.finditer(ddl)}
    if off-available: raise ValueError('未知或本版沒有的模組')
    gone={m[3]:m[4] for m in blocks.finditer(ddl) if m[1] in off}
    for block in blocks.finditer(ddl):
        if block[3]=='encounter_objects' and 'loss' in off:
            gone[block[3]]=block[4]
    sql=blocks.sub(lambda m:'' if m[3] in gone else m[0],ddl)
    if 'reserves' in off:
        sql=re.sub(r'(?ms)^-- BEGIN RES21.*?^-- END RES21\n','',sql)
        sql=re.sub(r'(?m)^-- 13b .*\n','',sql)
    if 'medical' in off:
        sql=re.sub(r'(?ms)^-- BEGIN MED22.*?^-- END MED22\n','',sql)
    def adapter(m):
        if m[1] not in gone: return m[0]
        fields=re.findall(r'^ +(\w+) +(uuid|text|integer|bigint|boolean|timestamptz|date|time|numeric\(\d+, *\d+\))(?= |,|\n|$)',gone[m[1]],re.M)
        if not fields: raise ValueError(m[1])
        return 'create view opt_api.'+m[1]+' with (security_invoker=true) as select '+', '.join(
            'null::'+ty+' as '+col for col,ty in fields)+' where false;'
    sql=re.sub(r'^create view opt_api\.(\w+) .*?;$',adapter,sql,flags=re.M)
    sql=re.sub(r'^create (?:unique index|index|constraint trigger|trigger) [^;]*? on (\w+)\b[^;]*;\n',
               lambda m:'' if m[1] in gone else m[0],sql,flags=re.M)
    sql=re.sub(r"^ \('(\w+)','O',[^\n]*\n",lambda m:'' if m[1] in gone else m[0],sql,flags=re.M)
    sql=sql.replace(",\n ) as manifest","\n ) as manifest")
    if set(gone).intersection(re.findall(r'\breferences (\w+)',sql)): raise ValueError('仍有外鍵引用停用表')
    rules=sorted({str(UUID(str(x))) for x in approved_rules})
    permitted='rule_version_id in ('+', '.join("'"+x+"'" for x in rules)+')' if rules else 'false'
    guards=['alter table adjudication.claim_calculations add constraint approved_profile check ('+permitted+');']
    if 'coordination' in off:
        guards.append("alter table product.benefit_coordination_rules add check (mode_code<>'EXCLUSIVE');")
    if 'finance' in off:
        guards+=["alter table entitlement.awarded_benefits add check (benefit_kind<>'WAIVER');",
                 "alter table settlement.settlement_adjustments add check (adjustment_code<>'OFFSET');",
                 "alter table settlement.settlement_authorizations add check (adjustment_code<>'OFFSET');"]
    return sql.rstrip().removesuffix('commit;')+'\n'+'\n'.join(guards)+'\ncommit;\n'

results=['版本,停用模組,表數,語法']
for k,fn,f in [('I',build_I,'insurance_claims_v0_1_9.md'),('L',build_L,'life_claims_simple_v0_1_9.md')]:
 txt=(Path(__file__).resolve().parents[2]/f).read_text()
 ddl=txt.split(chr(96)*3+'sql\n')[-1].split(chr(96)*3)[0]
 modules=sorted(set(re.findall(r'^-- @module (\w+)',ddl,re.M)))
 done=set()
 for n in range(len(modules)+1):
  for off in combinations(modules,n):
   q=fn(ddl,off)
   parser.parse_sql_json(q)
   for g in re.findall(r'(?ims)^create (?:or replace )?function .*?\$\$;',q):
    if 'plpgsql' in g[:350] and g not in done:
     parse_plpgsql(g)
     done.add(g)
   if k=='I' and {'loss','medical'} & set(off):
    assert 'join encounter_objects o using(change_id)' not in q
   assert 'expense_rate numeric' in q and 'if new.suspended then' in q
   results.append(','.join([k,'+'.join(off) or '完整',str(q.count('create table ')),'OK']))
 print(k,modules,len(done),len(results)-1)
assert len(results)==97
Path(__file__).with_name('profiles.csv').write_text('\n'.join(results)+'\n',encoding='utf-8-sig')
