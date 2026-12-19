"""Integration tests. Starts a disposable, Unix-socket-only PG18 cluster.
Requires initdb/pg_ctl on PATH, psycopg 3 and a non-root OS user.
No connection to the user's database. Never pass a production DSN.
"""
import json
import subprocess
import tempfile
from contextlib import contextmanager
from decimal import Decimal
from fractions import Fraction
from itertools import product, permutations
from pathlib import Path
from uuid import UUID, uuid4

import psycopg
from psycopg.types.json import Jsonb

from reference.br84 import payment
from reference.finance_intake import accept

from deployment import build


@contextmanager
def cluster():
    with tempfile.TemporaryDirectory(prefix='claims-') as temp:
        data = str(Path(temp) / 'data')
        subprocess.run(['initdb', '-D', data, '-U', 'bootstrap', '-A', 'trust',
                        '-E', 'UTF8', '--locale=C'], check=True, stdout=subprocess.DEVNULL)
        control = ['pg_ctl', '-D', data, '-w']
        subprocess.run(control + ['-l', temp+'/postgres.log', '-o',
            f"-k {temp} -c listen_addresses='' -p 55438", 'start'], check=True)
        try:
            def connect(name, user='builder'):
                db = psycopg.connect(host=temp, port=55438, dbname=name, user=user,
                                     autocommit=True, options='-c statement_timeout=10000')
                assert 180000 <= db.info.server_version < 190000
                db.execute('set default_transaction_isolation = serializable')
                return db
            with connect('postgres', 'bootstrap') as db:
                print('PostgreSQL', db.info.server_version)
                db.execute('create role builder login')
                db.execute('create role bridge login')
                for scope in ('run','split','reserve','payment','release'):
                    db.execute(f'create role claims_{scope}_verifier login')
                for name in ('split', 'bundled', 'finance'):
                    db.execute('create database '+name+' owner builder')
            yield connect
        finally:
            subprocess.run(control + ['stop', '-m', 'fast'], check=True)


def one(db, sql, *args):
    return db.execute(sql, args or None).fetchone()[0]


@contextmanager
def rejects(db, message, state='P0001'):
    try:
        with db.transaction():
            yield
    except psycopg.Error as exc:
        if exc.sqlstate != state or message not in exc.diag.message_primary:
            raise
    else:
        raise AssertionError('expected rejection: '+message)


def publish(db, rule, evidence):
    db.execute("""insert into product.rule_release_events
        values (%s,'PUBLISH',clock_timestamp(),'publisher',%s)""", (rule, evidence))


def release_cases(db,connect,name):
    def publish(db, rule, proof):
        db.execute("insert into catalog.rule_release_events values (%s,'PUBLISH',now(),'publisher',%s)",(rule,proof))
    def model(code):
        return one(db, """insert into rules.model_versions(model_code,version_code,language_version)
                   values (%s,'1','CORE-2') returning model_id""", code)

    with db.transaction():
        db.execute("insert into evidence.evidence_sources values ('T','test')")
        db.execute("insert into evidence.evidence_types values ('DOC','1','T','test')")
        proof = one(db, """insert into evidence.evidence_records(source_code,source_ref,version_ref,type_scheme,type_version,type_code,received_at)
                      values ('T','fixture','1','DOC','1','T',clock_timestamp()) returning evidence_id""")
        db.execute('insert into catalog.evidence_records values (%s)',(proof,))
        db.execute("insert into catalog.benefit_types values ('CORE','1','TEST','test')")
        clause = one(db,"insert into catalog.clauses(clause_scheme,clause_code,clause_name) values ('CORE','T','test') returning clause_id")
        version = one(db, """insert into catalog.clause_versions(clause_id,version_code,document_id)
                      values (%s,'1',%s) returning clause_version_id""", clause, proof)
        db.execute("insert into catalog.clause_benefits values (%s,'CORE','1','TEST')", (version,))
        rule = one(db, """insert into catalog.calculation_rule_versions(rule_scheme,rule_code,version_code,valid_from,recorded_at,artifact_ref)
                   values ('CORE','T','1',current_date,clock_timestamp(),'sha256:'||repeat('a',64)) returning rule_version_id""")
        db.execute("insert into catalog.benefit_rules values (%s,'T',%s,'CORE','1','TEST',false)", (rule, version))
        db.execute("insert into catalog.award_requirements values (%s,'NONE','MULTIPLE','BASE',1,'test',0)", (rule,))
        db.execute("insert into catalog.rule_fact_inputs values (%s,'claim_review_units',false)", (rule,))
        root, leaf = model('root'), model('leaf')
        for mid in (root,leaf):
            db.execute("insert into rules.nodes values (%s,'pay')", (mid,))
            db.execute("insert into rules.outputs values (%s,'PAYABLE','pay')", (mid,))
        db.execute("insert into rules.model_calls values (%s,'pay',%s,'PAYABLE')", (root, leaf))
        db.execute("insert into rules.bindings values (%s,%s)", (root,rule))
    with rejects(db,'model cycle'):
        db.execute("insert into rules.model_calls values (%s,'pay',%s,'PAYABLE')", (leaf,root))
        publish(db,rule,proof)
    with rejects(db,'node subtype'):
        publish(db,rule,proof)
    db.execute("insert into rules.constants values (%s,'pay','MONEY','100')", (leaf,))
    with rejects(db,'node cycle'):
        for a in ('A','B'):
            db.execute("insert into rules.nodes values (%s,%s)", (leaf,a))
            db.execute("insert into rules.operations values (%s,%s,'ADD')", (leaf,a))
        for a,b in [('A','B'),('B','A')]:
            db.execute("insert into rules.arguments values (%s,%s,1,%s),(%s,%s,2,'pay')", (leaf,a,b,leaf,a))
        publish(db,rule,proof)
    with rejects(db,'parameter contract'):
        db.execute("insert into rules.nodes values (%s,'unknown')", (leaf,))
        db.execute("insert into rules.operations values (%s,'unknown','NO_SUCH_OPERATOR')", (leaf,))
        publish(db,rule,proof)
    assert one(db,'select count(*) from catalog.rule_release_events') == 0
    with rejects(db,'missing or mismatched RELEASE'):
        publish(db,rule,proof)
    snapshot=one(db,"select rules.proposal85(%s,%s,'publisher')::text",rule,proof)
    with connect(name,'catalog_release_verifier') as verifier:
        verifier.execute("select catalog.approve84('RELEASE',%s,%s::jsonb)",(rule,snapshot))
    with rejects(db,'missing or mismatched RELEASE'):
        db.execute("update rules.constants set literal='999'")
        publish(db,rule,proof)
    # Start an editor snapshot before publication, then try to commit a stale edit.
    with connect(name) as editor, rejects(editor,'serialize','40001'):
        one(editor,'select count(*) from rules.constants')
        publish(db,rule,proof)
        editor.execute("update rules.constants set literal='999'")
    assert one(db,'select count(*) from rules.released_models') == 2
    for sql,label in [
        ("update rules.constants set literal='999'",'released model'),
        ("insert into rules.nodes select model_id,'late' from rules.model_versions",'released model'),
        ("delete from rules.outputs",'released model'),
        ("delete from rules.bindings",'released binding'),
        ("truncate rules.constants",'forbidden truncate'),
        ("delete from rules.release_manifests",'immutable manifest'),
        ("insert into catalog.benefit_coordination_rules select rule_version_id,'TERMINATED' from rules.bindings",'released product'),
        ("insert into catalog.required_reviews select rule_version_id,'LATE' from rules.bindings",'released product'),
        ("insert into party.parties(party_kind,display_name) values('PERSON','Test')",'Write typed history first')]:
        with rejects(db,label):
            db.execute(sql)
    assert one(db,'select literal from rules.constants') == '100'
    print('  publication: cycles, invalid drafts, transitive freeze, late inserts, projection OK')
    event=one(db,'select payload::text from catalog.outgoing where object_id=%s',rule)
    with connect(name,'claims_release_verifier') as verifier:
        verifier.execute("select claim.approve84('RELEASE',%s,%s::jsonb)",(rule,event))
    with connect(name,'claims_catalog_feed') as feed:
        feed.execute("select claim.receive_v1('catalog',%s,1,%s::jsonb)",(rule,event))
    return rule,proof,clause


def fx_grid(db):
    """Independent floor/ceil oracle. Permute row order while keeping source identity."""
    keys = [(UUID(int=1),'PRINCIPAL'),(UUID(int=1),'INTEREST'),(UUID(int=2),'PRINCIPAL')]
    matrix = []
    attempts = accepted = 0
    for n in (2,3):
        for values in product(range(1,6),repeat=n):
            for tenth in range(1,21):
                exact = [Fraction(v*tenth,10) for v in values]
                target = int(sum(exact)+Fraction(1,2))
                vectors = product(*(range(max(1,int(x)),1-(-x.numerator//x.denominator)) for x in exact))
                feasible = [v for v in vectors if sum(v)==target]
                def cost(v):
                    return sum(abs(a-b) for a,b in zip(v,exact)),tuple(-x for x in v)
                expected = min(feasible,key=cost) if feasible else None
                accepted += bool(feasible)
                for order in permutations(range(n)):
                    attempts += 1
                    lines = {keys[i]: values[i] for i in order}
                    try:
                        result,total = payment(lines,Decimal(tenth)/10,0)
                    except ValueError:
                        assert expected is None
                    else:
                        assert total==target and tuple(result[k] for k in keys[:n])==expected
                    src = [dict(allocation_id=str(k[0]),component_code=k[1],source_amount=v)
                           for k,v in lines.items()]
                    matrix.append(dict(src=src,tenth=tenth,expected=expected))
    for start in range(0,len(matrix),500):
        misses = one(db, """select count(*) from jsonb_array_elements(%s) q(x)
            where nullif(x->'expected','null'::jsonb) is distinct from
            (select jsonb_agg(amount order by allocation_id,component_code='INTEREST')
             from payment.expected84(x->'src',(x->>'tenth')::numeric/10,0))""",Jsonb(matrix[start:start+500]))
        assert misses == 0
    assert attempts==16000 and accepted==2601
    for places in range(1,5):
        src = [dict(allocation_id=str(keys[0][0]),component_code='PRINCIPAL',source_amount=100)]
        actual = one(db,"select amount from payment.expected84(%s,0.123457,%s)",Jsonb(src),places)
        assert actual == payment({keys[0]:100},'0.123457',places)[1]
    print('  FX: 3000 cases, 16000 permutations, SQL = Python = exhaustive oracle, 399 review')


def main():
    with cluster() as connect:
        exports = []
        with connect('postgres','bootstrap') as admin:
            admin.execute('create role catalog_release_verifier login')
            admin.execute('create role claims_catalog_feed login')
        for name,options in [('split',None),('bundled',['reserves','payment_options'])]:
            with connect(name) as db, connect(name,'claims_payment_verifier') as checker:
                db.execute(build('claims',options))
                db.execute(build('catalog'))
                print(name,one(db,"select count(*) from pg_tables where schemaname not in ('pg_catalog','information_schema')"),'tables')
                refs = release_cases(db,connect,name)
                exports.append(money_cases(connect,name,db,checker,refs))
                fx_grid(db)
        with connect('finance') as db:
            db.execute(build('finance'))
            db.execute(Path(__file__).with_name("finance_cases.sql").read_text())
            for rows in exports:
                receipt=accept(db,rows)
                assert receipt[1:]==('ACCEPTED',2) and accept(db,rows[::-1])==receipt
                assert all((r['benefit_scheme'], r['benefit_version']) == ('CORE', '1') for r in rows)
                for altered in ([dict(r,amount=Decimal(3)-r['amount']) for r in rows],
                                [dict(r,benefit_scheme='OTHER') for r in rows],
                                [dict(r,benefit_version='2') for r in rows]):
                    try:
                        accept(db,altered)
                    except ValueError as exc:
                        assert 'conflicting' in str(exc)
                    else:
                        raise AssertionError('conflicting finance retry accepted')
            assert one(db,'select count(*) from finance.payables')==2
            print('finance: isolated export, exact retry, changed lines, cancellation and journal OK')


def other_coverage_cases(db, run, party, proof):
    # Same party, same raw code. Only a correction to the selected scheme and
    # edition (including a move away from it) should make this run stale.
    with db.transaction(force_rollback=True):
        insurer = uuid4()
        change = one(db, """insert into claim.fact_changes
            (entity_name,operation,effective_on,recorded_at,actor_ref,change_note)
            values('parties','ASSERT',current_date,clock_timestamp(),'review','fixture')
            returning change_id""")
        db.execute("insert into claim.change_sources values(%s,%s)", (change, proof))
        db.execute("insert into claim.h_parties values(%s,%s,'ORG','Insurer')", (change, insurer))
        db.execute("insert into party.organizations values(%s)", (insurer,))
        db.execute("""insert into product.benefit_types values
            ('ALT','1','TEST','alternate'),('CORE','2','TEST','revised')""")
        scope = """insert into adjudication.run_check_scopes
            values(%s,'OTHER',1,%s,%s,'CORE',%s,'TEST')"""
        with rejects(db, "foreign key", "23503"):
            db.execute(scope, (run, proof, party, None))
        db.execute(scope, (run, proof, party, '1'))
        events = []
        for series, rev, scheme, version in (
            ('A', 1, 'ALT', '1'), ('B', 1, 'CORE', '2'),
            ('C', 1, 'CORE', '1'), ('C', 2, 'ALT', '1'),
        ):
            key = uuid4()
            events.append(key)
            db.execute("""insert into adjudication.other_insurance_coverages
                values(%s,%s,%s,null,%s,null,100,'USD',clock_timestamp(),%s)""",
                (key, insurer, series, party, proof))
            db.execute("""insert into adjudication.other_coverage_versions
                values(%s,%s,%s,%s,%s,'TEST',false)""", (key, series, rev, scheme, version))
        hits = db.execute("""select event_id from claim.v_rule_scope_hits
            where kind='OTHER_COVERAGE' and run_id=%s""", (run,)).fetchall()
        assert {k for k, in hits} == set(events[2:]), hits
    print("  other coverage: cross-scheme and cross-edition matches excluded, reclassification detected")


def money_cases(connect,name,db,checker,refs,registered=None):
    rule, proof, clause = refs
    # Model only the upstream records needed for these boundary tests. Isolate
    # fixture loading in the disposable administrator connection. No tested
    # operation runs in this session or relies on persisting a trigger change.
    with connect(name,'bootstrap') as seed, seed.transaction():
        seed.execute("set local session_replication_role=replica")
        case,unit,cov,party,term,run,bad,change,decision,split,benefit,inst,alloc,recipient,order,line,batch,auth = (
            uuid4() for _ in range(18))
        def add(table, values, *args):
            seed.execute('insert into '+table+' values ('+values+')', args)
        if registered:
            case,cov,party,subject = registered
        else:
            subject=party
            add('party.parties',"%s,'PERSON','test'",party)
            add('claim.policy_claims',"%s,uuidv7(),'USD'",case)
        add('claim.claim_review_units',"%s,%s,%s,%s,'B','O'",unit,case,cov,subject)
        add('claim.fact_changes',"%s,'claim_review_units',null,'ASSERT',current_date,now(),'seed'",change)
        add('claim.h_claim_review_units',"%s,%s,%s,%s,%s,'B','O'",change,unit,case,cov,subject)
        add('policy.coverage_benefits',"%s,%s,'B','CORE','1','TEST'",clause,cov)
        add('policy.coverage_terms(coverage_term_id,coverage_id,valid_from,recorded_at,evidence_id)',
            '%s,%s,current_date,now(),%s',term,cov,proof)
        add('policy.coverage_amounts',"%s,'BASE',100,'USD'",term)
        for k,amount in [(run,100),(bad,500)]:
            add('adjudication.claim_calculations',"%s,%s,%s,current_date,now(),now(),%s,'engine',%s",
                k,unit,rule,proof,amount)
            if registered:
                seed.execute('insert into claim.run_cover select %s,claim_id,contract_revision from claim.loss_cover where claim_id=%s',(k,case))
            add('adjudication.run_evidence','%s,%s',k,proof)
            add('adjudication.run_fact_checks',"""%s,'claim_review_units','USED',
                encode(sha256(convert_to(%s::text||'@'||(current_date-date '2000-01-01')::text,'UTF8')),'hex'),null,%s""",k,change,proof)
            add('adjudication.run_fact_changes','%s,%s,current_date',k,change)
            add('adjudication.run_coverage_terms','%s,%s',k,term)
            add('adjudication.run_award_bases','%s,%s,%s',k,term,amount)
            add('adjudication.calculation_items',"%s,1,'BASE',%s",k,amount)
    assert one(db,'show session_replication_role')=='origin'
    assert one(db,'show is_superuser')=='off' and one(checker,'show is_superuser')=='off'
    other_coverage_cases(db, run, party, proof)
    def envelope(scope,k,header):
        return one(db,'select claim.envelope84(%s,%s,%s)::text',scope,k,Jsonb(header))
    def approve(scope,k,payload):
        with connect(name,f'claims_{scope.lower()}_verifier') as verifier:
            verifier.execute("select claim.approve84(%s,%s,%s::jsonb)",(scope,k,payload))
    with rejects(db,'independent verifier'):
        db.execute("select claim.approve84('RUN',%s,'{}')",(run,))
    with rejects(checker,'independent verifier'):
        checker.execute("select claim.approve84('RUN',%s,'{}')",(run,))
    with rejects(checker,'permission denied','42501'):
        checker.execute("insert into payment.payment_requests default values")
    with rejects(db,'missing or mismatched'):
        db.execute("select claim.require_approval84('RUN',%s,'{}')",(run,))
    def archive(k,h='a'):
        db.execute("""insert into adjudication.run_archives
            values (%s,repeat('e',64),repeat(%s,64),repeat('1',64),repeat('2',64))""",(k,h))
    with rejects(db,'CLM75'):
        archive(bad)
    assert one(db,'select claim.check_cap84(100,1,0,100)')
    assert not one(db,'select claim.check_cap84(100,1,0,500)')
    assert one(db,"select entitlement.group_gcd84(n) from (values(3),(1),(2)) t(n)")==1
    assert one(db,"select entitlement.group_gcd84(n) from (values(6),(2),(4)) t(n)")==2
    with rejects(db,'wrong rule artifact'):
        archive(run,'f')
    with rejects(db,'missing or mismatched RUN'):
        archive(run)
    run_header = dict(run_id=str(run),engine_hash='e'*64,rule_hash='a'*64,
                      input_hash='1'*64,output_hash='2'*64)
    expected_run = envelope('RUN',run,run_header)
    assert json.loads(expected_run)['basis']['award_cap']==100
    approve('RUN',run,expected_run)
    with rejects(db,'missing or mismatched RUN'):
        db.execute("insert into adjudication.run_archives values (%s,repeat('e',64),repeat('a',64),repeat('3',64),repeat('2',64))",(run,))
    archive(run)
    print('  archive: artifact, approval, changed input hash rejected, valid archive accepted')
    with connect(name,'bootstrap') as seed, seed.transaction():
        seed.execute("set local session_replication_role=replica")
        add('adjudication.claim_decisions',"%s,100,null,%s,now(),'APPROVED',null,'reviewer'",decision,run)
        add('entitlement.allocation_decisions',"%s,%s,null,now(),'reviewer','INITIAL'",split,decision)
        obligation = uuid4()
        # Keep the actual projection trigger active for this pre-existing
        # award fixture. Restore its mode before leaving the seed transaction.
        if registered:
            seed.execute("alter table adjudication.decision_seals enable always trigger send_adjustment")
        add('adjudication.decision_seals','%s,now()',decision)
        if registered:
            seed.execute("alter table adjudication.decision_seals enable trigger send_adjustment")
        add('entitlement.allocation_evidence','%s,%s',split,proof)
        add('entitlement.allocation_terms','%s,null,1,0,null',split)
        add('entitlement.beneficiary_findings',"%s,%s,'LEGAL','ELIGIBLE',100",split,party)
        add('entitlement.beneficiary_shares',"%s,%s,'PROPORTIONAL',1,1",split,party)
        add('entitlement.benefit_obligations',"%s,%s,'due'",obligation,unit)
        add('entitlement.period_rights',"%s,%s,%s,100",split,party,obligation)
        add('entitlement.awarded_benefits',"%s,%s,'CASH'",benefit,split)
        add('entitlement.benefit_installments','%s,%s,1,current_date,100,current_date,%s',inst,benefit,obligation)
        add('entitlement.benefit_allocations','%s,%s,%s,100',alloc,inst,party)

    def seal():
        db.execute("insert into entitlement.allocation_seals values (%s,clock_timestamp())",(split,))
    with rejects(db,'missing or mismatched SPLIT'):
        seal()
    approve('SPLIT',split,envelope('SPLIT',split,{}))
    seal()
    print('  allocation: sealed only with independent approval')
    with connect(name,'bootstrap') as seed, seed.transaction():
        seed.execute("set local session_replication_role=replica")
        assignment=uuid4()
        add('entitlement.benefit_recipient_assignments',
            "false,%s,%s,null,now(),'tester',null",assignment,alloc)
        add('entitlement.benefit_recipients',
            "%s,%s,%s,'SELF',100,1,null",recipient,assignment,party)
        add('settlement.settlement_adjustments',"%s,'I','INTEREST',1",alloc)
        add('payment.payment_instructions',"%s,%s,%s,'TWD',3",order,name,party)
        add('payment.instruction_lines','%s,%s,%s,2,1,uuidv7()',order,alloc,recipient)
        add('claim.claim_reserve_lines',"%s,%s,'CORE','1','BASE'",line,unit)
        add('claim.reserve_denominations',"%s,'EUR'",line)
        add('claim.reserve_authorities',"%s,%s,uuidv7(),now()-interval '1 day',now()+interval '1 day',500,%s",auth,case,proof)

    print('  multiplier: forged cap and matching overstated amount rejected')

    # Every proposed reserve leg must independently match its original quote.
    def reserve(output):
        db.execute("insert into claim.reserve_batches values (%s,%s,clock_timestamp(),%s,1)",(batch,case,party))
        db.execute("insert into claim.reserve_proposals values ('entry',%s,%s,'TWD',100)",(batch,line))
        db.execute("""insert into claim.reserve_conversions values
           ('entry',1,0.5,2,now(),%s,50),('entry',2,1.5,2,now(),%s,%s)""",(proof,proof,output))
    with rejects(db,'reserve FX mismatch'):
        reserve(74)
    with db.transaction():
        reserve(75)
    def ruling():
        db.execute('insert into claim.reserve_rulings values (%s,%s,clock_timestamp(),true)',(batch,auth))
    with rejects(db,'missing or mismatched RESERVE'):
        ruling()
    expected = envelope('RESERVE',batch,{})
    assert json.loads(expected)['amounts'][0]['claim_amount']==75
    approve('RESERVE',batch,expected)
    ruling()
    print('  reserve: wrong second leg and missing approval rejected, verified two-leg posting basis accepted')

    def quote(rate):
        db.execute("insert into payment.fx_confirmations values (%s,%s,0,%s)",(order,rate,proof))
    with rejects(db,'check constraint','23514'):
        quote('0.12345678')
    quote('1.5')
    ids = sorted([uuid4(),uuid4()],reverse=True)
    def propose(principal=2):
        db.execute("""insert into payment.payment_request_sources values
          (%s,%s,%s,'PRINCIPAL',%s),(%s,%s,%s,'INTEREST',%s)""",
          (ids[0],order,alloc,principal,ids[1],order,alloc,3-principal))
    def submit(payee='P'):
        db.execute("insert into payment.payment_requests(instruction_id,payee_ref) values (%s,%s)",(order,payee))
    with rejects(db,'null value','23502'):
        db.execute("""insert into payment.payment_request_sources(instruction_id,allocation_id,component_code,line_amount)
                     values (%s,%s,'PRINCIPAL',2)""",(order,alloc))
    with rejects(db,'invalid FX apportionment'):
        propose(1)
        submit()
    with rejects(db,'missing or mismatched PAYMENT'):
        propose()
        submit()
    # A verifier reconstructs its own payload from trusted upstream values.
    expected = json.dumps(dict(
        algorithm='FX-POSITIVE-1',payee_ref='P',
        instruction=dict(instruction_id=order,idempotency_key=name,payee_id=party,
                         currency_code='TWD',requested_amount=3),
        fx=dict(instruction_id=order,rate=1.5,rounding_scale=0,evidence_id=proof),
        lines=[dict(instruction_id=order,allocation_id=alloc,benefit_recipient_id=recipient,
                    settlement_id=one(db,'select settlement_id from payment.instruction_lines'),
                    reserved_amount=2,interest_amount=1)],
        sources=[dict(request_line_id=rid,instruction_id=order,allocation_id=alloc,
                      component_code=code,line_amount=amt)
                 for rid,code,amt in zip(ids,['PRINCIPAL','INTEREST'],[2,1])]),default=str)
    approve('PAYMENT',order,expected)
    approve('PAYMENT',order,expected)
    with rejects(checker,'conflicting approval'):
        checker.execute("select claim.approve84('PAYMENT',%s,'{}')",(order,))
    with rejects(db,'missing or mismatched PAYMENT'):
        propose()
        submit('other')
    with db.transaction():
        propose()
        submit()
    assert one(db,"select sum(amount) from payment.v_request_export")==3
    assert one(db,"select amount from payment.v_request_export where component_code='PRINCIPAL'")==2
    print('  payment: precision, missing ID, swapped components, forged/missing approval and changed payee rejected')
    db.execute('grant usage on schema payment to bridge')
    db.execute('grant execute on function payment.export84(uuid) to bridge')
    with connect(name,'bridge') as bridge:
        with rejects(bridge,'permission denied','42501'):
            bridge.execute('select * from payment.payment_instructions')
        cursor=bridge.execute("select * from payment.export84(%s)",(order,))
        rows=[dict(zip([c.name for c in cursor.description],row)) for row in cursor]
    print('  payment: exact retry and verified export OK')
    return rows


if __name__ == '__main__':
    main()
