"""Optional BR-73 finance-side adapter. Consumes only the exported request.

The caller authenticates the claims channel, decodes UUID/timestamptz/numeric
losslessly and retries the *whole* transaction on serialization failures.
The connection is to finance only. No access to the claims DB is needed.
"""
from decimal import Decimal
from uuid import UUID

HEADER = ('request_id', 'idempotency_key', 'payee_ref', 'submitted_at',
          'currency_code', 'requested_amount')
LINE = ('request_line_id', 'benefit_scheme', 'benefit_version', 'benefit_code', 'component_code', 'amount')


def _money(value):
    if (not isinstance(value, Decimal) or not value.is_finite()
            or not 0 < value < 10**18 or value != value.quantize(Decimal('0.0001'))):
        raise ValueError('invalid finance amount')


def accept(connection, rows):
    """Accept an entire request or return the original immutable receipt."""
    if not rows or any(set(row) != set(HEADER + LINE) for row in rows):
        raise ValueError('empty request or fields outside BR-73')
    headers = {tuple(row[k] for k in HEADER) for row in rows}
    if len(headers) != 1:
        raise ValueError('mixed payment headers')
    header, = headers
    request_id, key, _, timestamp, _, total = header
    if not isinstance(request_id, UUID) or timestamp.utcoffset() is None:
        raise ValueError('invalid request ID or clock')
    _money(total)
    lines = {}
    for row in rows:
        line_id, scheme, version, benefit, component, amount = (row[k] for k in LINE)
        if any(not isinstance(x, str) or len(x.split()) != 1 or x.strip() != x
               for x in (scheme, version)):
            raise ValueError('invalid benefit namespace')
        _money(amount)
        if not isinstance(line_id, UUID) or line_id.version != 4 or line_id in lines:
            raise ValueError('invalid or duplicate request line')
        lines[line_id] = (scheme, version, benefit, component, amount)
    if sum(line[-1] for line in lines.values()) != total:
        raise ValueError('incomplete request')

    if connection.info.transaction_status != 0:
        raise ValueError('intake owns its finance transaction')
    with connection.transaction():
        connection.execute('set transaction isolation level serializable')
        existing = connection.execute("""
            select request_id,idempotency_key,payee_ref,submitted_at,currency_code,requested_amount
            from finance.payables where claims_import and (request_id=%s or idempotency_key=%s)
        """, (request_id,key)).fetchall()
        if existing:
            previous = connection.execute("""
                select request_line_id,benefit_scheme,benefit_version,benefit_code,component_code,amount
                from finance.payable_lines where request_id=%s
            """, (request_id,)).fetchall()
            if existing != [header] or {r[0]:r[1:] for r in previous} != lines:
                raise ValueError('conflicting request identity or content')
        else:
            for line_id, line in sorted(lines.items()):
                connection.execute("""insert into finance.payable_lines
                    (request_line_id,request_id,benefit_scheme,benefit_version,benefit_code,component_code,amount)
                    values (%s,%s,%s,%s,%s,%s,%s)""", (line_id,request_id,*line))
            connection.execute("""insert into finance.payables
                (request_id,idempotency_key,payee_ref,submitted_at,currency_code,requested_amount,claims_import)
                values (%s,%s,%s,%s,%s,%s,true)""", header)
            connection.execute("""insert into finance.payable_events
                (request_id,event_no,event_ref,state_code,actor_ref,occurred_at)
                values (%s,1,%s,'ACCEPTED',current_user,greatest(clock_timestamp(),%s))""",
                (request_id,'ACK/'+str(request_id),timestamp))
        receipt = connection.execute("""select result_ref,state_code,event_no
            from finance.v_response_events where request_id=%s order by event_no limit 1""",
            (request_id,)).fetchone()
        if receipt is None:
            raise ValueError('missing intake receipt')
        return receipt
